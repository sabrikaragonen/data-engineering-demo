/* @bruin
name: gold.dim_match
type: duckdb.sql
depends:
- silver.fixture_participants
- silver.fixture_scores
- silver.fixtures
- silver.awards_league_points
- silver.conformed_round_type
- silver.is_league_match
- silver.is_match_finished
- silver.league_local_tz
- silver.stages
- silver.team_names
columns:
- name: match_sk
  checks:
  - name: not_null
  - name: unique
- name: match_id
- name: match_name
- name: match_type
  checks:
  - name: not_null
custom_checks:
- name: match_id_not_null
  count: 0
  query: SELECT 1 FROM gold.dim_match WHERE (match_sk > 0) AND match_id IS NULL
- name: match_id_unique
  count: 0
  query: SELECT 1 FROM gold.dim_match WHERE (match_sk > 0) AND match_id IS NOT NULL GROUP BY match_id, _source HAVING count(*) > 1
- name: match_name_not_null
  count: 0
  query: SELECT 1 FROM gold.dim_match WHERE (match_sk > 0) AND match_name IS NULL
- name: match_type_accepted_values
  count: 0
  query: SELECT 1 FROM gold.dim_match WHERE match_type NOT IN ('Regular League', 'Knockout', 'Unknown Match Type', 'Not Applicable
    Match Type')
- name: assert_dimension_dummy_rows
  query: |-
    SELECT expected_sk FROM (VALUES (-1), (-2)) AS t(expected_sk)
    WHERE expected_sk NOT IN (SELECT match_sk FROM gold.dim_match)
  count: 0
- name: assert_min_row_count
  query: |-
    SELECT COUNT(*) AS actual, 1000 AS min_expected
    FROM gold.dim_match
    WHERE match_sk > 0
    HAVING COUNT(*) < 1000
  count: 0
@bruin */

-- Preserve surrogate keys already assigned to business keys.
BEGIN TRANSACTION;
CREATE SCHEMA IF NOT EXISTS gold;
CREATE TEMP TABLE next_dim_match AS
WITH regular_season_max AS (
    SELECT
        f.season_id,
        f._source,
        MAX(TRY_CAST(f.round_name AS INTEGER)) AS max_round
    FROM silver.fixtures f
    JOIN silver.stages sg ON sg.id = f.stage_id
    WHERE sg.name = 'Regular Season'
      AND TRY_CAST(f.round_name AS INTEGER) IS NOT NULL
    GROUP BY f.season_id, f._source
),
participants_pivot AS (
    SELECT
        fixture_id,
        _source,
        MAX(CASE WHEN location = 'home' THEN team_id        END) AS home_team_id,
        MAX(CASE WHEN location = 'home' THEN team_name       END) AS home_team_name,
        MAX(CASE WHEN location = 'home' THEN team_short_code END) AS home_team_code,
        MAX(CASE WHEN location = 'away' THEN team_id        END) AS away_team_id,
        MAX(CASE WHEN location = 'away' THEN team_name       END) AS away_team_name,
        MAX(CASE WHEN location = 'away' THEN team_short_code END) AS away_team_code
    FROM silver.fixture_participants
    GROUP BY fixture_id, _source
),
name_map AS (
    SELECT team_id, display_name, team_short_name AS short_name
    FROM silver.team_names
),
scores_pivot AS (
    SELECT
        fixture_id,
        _source,
        MAX(CASE WHEN description = 'CURRENT' AND side = 'home' THEN goals END) AS goals_home,
        MAX(CASE WHEN description = 'CURRENT' AND side = 'away' THEN goals END) AS goals_away
    FROM silver.fixture_scores
    GROUP BY fixture_id, _source
),
src AS (
    SELECT
        f.id                                                                     AS match_id,
        f._source                                                                AS _source,
        -- Conformed round type: one vocabulary across leagues.
        -- Scottish Premiership (501) models its post-split phase as fixture
        -- GROUPS (stage '2nd Phase' + groups 'Championship Group'/'Relegation
        -- Group') and names its pre-split stage inconsistently across seasons
        -- ('Regular Season' in 2025/26, '1st Phase' in 2026/27); map both onto
        -- the round types the Danish stage names already carry.
        silver.conformed_round_type(f.league_id, sg.name, f.group_name, f.round_name)
                                                                                 AS match_round_type,
        CASE
            -- Highlightly carries the number inside the label ("Apertura - 14");
            -- knockout rounds have none and stay NULL.
            WHEN f._source = 'highlightly'
                THEN TRY_CAST(regexp_extract(f.round_name, ' - ([0-9]+)$', 1) AS INTEGER)
            WHEN sg.name != 'Regular Season'
                 AND TRY_CAST(f.round_name AS INTEGER) IS NOT NULL
                 AND TRY_CAST(f.round_name AS INTEGER) <= rsm.max_round
            THEN TRY_CAST(f.round_name AS INTEGER) + rsm.max_round
            ELSE TRY_CAST(f.round_name AS INTEGER)
        END                                                                      AS match_round_number,
        -- match_type is the POINTS-BEARING distinction, not a description of
        -- the format: 'Regular League' puts points on the table, 'Knockout'
        -- does not. The two happen to coincide with format for every league we
        -- hold, but do not infer format from the label — a league running its
        -- title play-off as a round-robin would still be 'Knockout' here.
        CASE
            WHEN silver.awards_league_points(f.league_id, sg.type_developer_name, sg.name,
                                        f.group_name, f.round_name)
            THEN 'Regular League'
            ELSE 'Knockout'
        END                                                                      AS match_type,
        COALESCE(nm_h.display_name, pp.home_team_name, '') || ' - ' || COALESCE(nm_a.display_name, pp.away_team_name, '') AS match_name,
        COALESCE(nm_h.short_name, pp.home_team_code, pp.home_team_name, '')
            || ' - ' || COALESCE(nm_a.short_name, pp.away_team_code, pp.away_team_name, '')      AS match_short_name,
        CASE WHEN silver.is_match_finished(f._source, f.state_developer_name, f.state_name,
                                       sp.goals_home IS NOT NULL)
             THEN sp.goals_home::VARCHAR || ' - ' || sp.goals_away::VARCHAR
        END                                                                      AS match_result,
        -- Kick-off in the league's local time
        lpad(EXTRACT(hour   FROM (f.starting_at::TIMESTAMP AT TIME ZONE 'UTC')
             AT TIME ZONE silver.league_local_tz(f.league_id))::VARCHAR, 2, '0')
            || ':'
            || lpad(EXTRACT(minute FROM (f.starting_at::TIMESTAMP AT TIME ZONE 'UTC')
             AT TIME ZONE silver.league_local_tz(f.league_id))::VARCHAR, 2, '0')
                                                                                 AS kick_off_time,
        f.state_name                                                             AS match_status
    FROM silver.fixtures f
    -- LEFT, not INNER: Highlightly has no stage entity, so an inner join would
    -- drop its fixtures before the scope macro ever judged them.
    LEFT JOIN silver.stages      sg  ON sg.id          = f.stage_id
    LEFT JOIN regular_season_max       rsm ON rsm.season_id = f.season_id AND rsm._source = f._source
    LEFT JOIN participants_pivot       pp  ON pp.fixture_id = f.id AND pp._source = f._source
    LEFT JOIN scores_pivot             sp  ON sp.fixture_id = f.id AND sp._source = f._source
    LEFT JOIN name_map                 nm_h ON nm_h.team_id = pp.home_team_id
    LEFT JOIN name_map                 nm_a ON nm_a.team_id = pp.away_team_id
    -- League matches only; what counts varies by league (see the macro)
    WHERE silver.is_league_match(f.league_id, sg.type_developer_name)
)
SELECT

    ROW_NUMBER() OVER (ORDER BY match_id, _source) AS match_sk,

    match_id,
    match_round_type,
    match_round_number,
    -- A round without a number is named by its round alone. Concatenating
    -- unconditionally collapsed the whole label to NULL for every knockout
    -- fixture, which is every Liga MX liguilla match.
    CASE
        WHEN match_round_number IS NULL THEN match_round_type
        ELSE match_round_type || ' - ' || match_round_number::VARCHAR
    END                                                     AS match_round_name,
    match_type,
    match_name,
    match_short_name,
    match_result,
    kick_off_time,
    match_status,
    _source
FROM src;

CREATE TABLE IF NOT EXISTS gold.dim_match AS SELECT * FROM next_dim_match WHERE false;

MERGE INTO gold.dim_match AS t
USING (
    SELECT n.* REPLACE (n.match_sk + keys.max_key AS match_sk)
    FROM next_dim_match AS n
    CROSS JOIN (SELECT coalesce(max(match_sk), 0) AS max_key FROM gold.dim_match WHERE match_sk > 0) AS keys
) AS s
ON t.match_sk > 0 AND t.match_id IS NOT DISTINCT FROM s.match_id AND t._source IS NOT DISTINCT FROM s._source
WHEN MATCHED THEN UPDATE SET
    match_round_type = s.match_round_type,
    match_round_number = s.match_round_number,
    match_round_name = s.match_round_name,
    match_type = s.match_type,
    match_name = s.match_name,
    match_short_name = s.match_short_name,
    match_result = s.match_result,
    kick_off_time = s.kick_off_time,
    match_status = s.match_status
WHEN NOT MATCHED THEN INSERT BY NAME;

DELETE FROM gold.dim_match WHERE match_sk IN (-1, -2);
INSERT INTO gold.dim_match SELECT * FROM (VALUES (-1, NULL::INTEGER, 'Unknown Match Round Type', NULL::INTEGER, 'Unknown Match Round Name', 'Unknown Match Type', 'Unknown Match', 'Unknown Match', 'Unknown Match Result', 'Unknown', 'Unknown Match Status', NULL::VARCHAR), (-2, NULL::INTEGER, 'Not Applicable Match Round Type', NULL::INTEGER, 'Not Applicable Match Round Name', 'Not Applicable Match Type', 'Not Applicable Match', 'Not Applicable Match', 'Not Applicable Match Result', 'Not Applicable', 'Not Applicable Match Status', NULL::VARCHAR)) t(match_sk, match_id, match_round_type, match_round_number, match_round_name, match_type, match_name, match_short_name, match_result, kick_off_time, match_status, _source);
DROP TABLE next_dim_match;
COMMIT;
