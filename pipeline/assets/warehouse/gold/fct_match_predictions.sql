/* @bruin
name: gold.fct_match_predictions
type: duckdb.sql
materialization:
  type: table
depends:
- gold.dim_date
- gold.dim_league
- gold.dim_match
- gold.dim_opponent_team
- gold.dim_team
- silver.fixture_participants
- enrichment.match_predictions
columns:
- name: date_sk
  checks:
  - name: not_null
- name: team_sk
  checks:
  - name: not_null
- name: opponent_team_sk
  checks:
  - name: not_null
- name: league_sk
  checks:
  - name: not_null
- name: match_sk
  checks:
  - name: not_null
- name: team_side_sk
  checks:
  - name: not_null
- name: win_probability
  checks:
  - name: not_null
- name: draw_probability
  checks:
  - name: not_null
- name: loss_probability
  checks:
  - name: not_null
- name: predicted_goals_scored
  checks:
  - name: not_null
- name: predicted_goals_conceded
  checks:
  - name: not_null
- name: predicted_points
  checks:
  - name: not_null
- name: model_version
  checks:
  - name: not_null
- name: predicted_at
  checks:
  - name: not_null
custom_checks:
- name: team_side_sk_accepted_values
  count: 0
  query: SELECT 1 FROM gold.fct_match_predictions WHERE team_side_sk NOT IN (1, 2)
- name: unique_grain
  count: 0
  query: SELECT 1 FROM gold.fct_match_predictions GROUP BY match_sk, team_side_sk HAVING count(*) > 1
- name: assert_fct_match_predictions_fk_integrity
  query: |-
    -- Every prediction must resolve to real dimension rows (not Unknown/-1).
    -- An unresolved FK means the producer predicted a fixture the warehouse does
    -- not know, or a dimension join broke — either way the prediction would
    -- otherwise vanish or mislead silently in reporting.
    SELECT 'date_sk'          AS fk, match_sk FROM gold.fct_match_predictions
    WHERE date_sk = -1
    UNION ALL
    SELECT 'team_sk',          match_sk FROM gold.fct_match_predictions
    WHERE team_sk = -1
    UNION ALL
    SELECT 'opponent_team_sk', match_sk FROM gold.fct_match_predictions
    WHERE opponent_team_sk = -1
    UNION ALL
    SELECT 'league_sk',        match_sk FROM gold.fct_match_predictions
    WHERE league_sk = -1
    UNION ALL
    SELECT 'match_sk',         match_sk FROM gold.fct_match_predictions
    WHERE match_sk = -1
  count: 0
- name: assert_fct_match_predictions_two_rows_per_match
  query: |-
    -- Every predicted match must have exactly 2 rows: home + away perspective.
    -- One row means a missing participant leg; more means a broken incremental merge.
    SELECT match_sk, count(*) AS row_count
    FROM gold.fct_match_predictions
    WHERE match_sk > 0
    GROUP BY match_sk
    HAVING count(*) != 2
  count: 0
- name: assert_fct_match_predictions_valid_probabilities
  query: |-
    -- A prediction row is only trustworthy if its probabilities are possible:
    -- each within [0, 1], the three summing to 1, and predicted_points consistent
    -- with them (3·win + 1·draw). Violations mean producer garbage reached gold
    -- and must block the publish.
    SELECT match_sk, team_side_sk, win_probability, draw_probability, loss_probability, predicted_points
    FROM gold.fct_match_predictions
    WHERE win_probability  NOT BETWEEN 0 AND 1
       OR draw_probability NOT BETWEEN 0 AND 1
       OR loss_probability NOT BETWEEN 0 AND 1
       OR ABS(win_probability + draw_probability + loss_probability - 1) > 0.001
       OR ABS(predicted_points - (3 * win_probability + draw_probability)) > 0.001
  count: 0
@bruin */

-- Pre-match win/draw/loss probabilities at team-side grain: two rows per
-- fixture, each from that team's perspective, mirroring fct_team_matches.
-- Predictions freeze two days out, so past rows never change here.
WITH participants AS (
    SELECT fixture_id, team_id, location, _source
    FROM silver.fixture_participants
),
match_teams AS (
    SELECT
        p.fixture_id,
        p._source,
        p.team_id,
        p.location,
        opp.team_id AS opponent_team_id
    FROM participants p
    JOIN participants opp
        ON opp.fixture_id = p.fixture_id
       AND opp._source    = p._source
       AND opp.location  != p.location
),
src AS (
    SELECT
        s.match_id,
        s.league_id,
        s._source,
        s.kickoff_at,
        mt.team_id,
        mt.opponent_team_id,
        mt.location,
        CASE mt.location WHEN 'home' THEN s.home_win_prob  ELSE s.away_win_prob  END AS win_probability,
        s.draw_prob                                                                  AS draw_probability,
        CASE mt.location WHEN 'home' THEN s.away_win_prob  ELSE s.home_win_prob  END AS loss_probability,
        CASE mt.location WHEN 'home' THEN s.home_goals_exp ELSE s.away_goals_exp END AS predicted_goals_scored,
        CASE mt.location WHEN 'home' THEN s.away_goals_exp ELSE s.home_goals_exp END AS predicted_goals_conceded,
        s.model_version,
        s.predicted_at
    FROM enrichment.match_predictions s
    JOIN match_teams mt
        ON mt.fixture_id = s.match_id
       AND mt._source    = s._source
)
SELECT
    COALESCE(dd.date_sk,            -1) AS date_sk,
    COALESCE(dteam.team_sk,         -1) AS team_sk,
    COALESCE(dopp.opponent_team_sk, -1) AS opponent_team_sk,
    COALESCE(dl.league_sk,          -1) AS league_sk,
    COALESCE(dm.match_sk,           -1) AS match_sk,
    CASE src.location
        WHEN 'home' THEN 1
        WHEN 'away' THEN 2
        ELSE -1
    END                                 AS team_side_sk,
    src.win_probability,
    src.draw_probability,
    src.loss_probability,
    src.predicted_goals_scored,
    src.predicted_goals_conceded,
    ROUND(3 * src.win_probability + src.draw_probability, 4) AS predicted_points,
    src.model_version,
    src.predicted_at
FROM src
LEFT JOIN gold.dim_date          dd    ON dd.date               = src.kickoff_at::DATE
-- Provider-keyed dims match on (natural key, _source): an id identifies an
-- entity only within the feed that minted it.
LEFT JOIN gold.dim_team          dteam ON dteam.team_id         = src.team_id          AND dteam._source = src._source
LEFT JOIN gold.dim_opponent_team dopp  ON dopp.opponent_team_id = src.opponent_team_id AND dopp._source  = src._source
LEFT JOIN gold.dim_league        dl    ON dl.league_id          = src.league_id        AND dl._source    = src._source
LEFT JOIN gold.dim_match         dm    ON dm.match_id           = src.match_id         AND dm._source    = src._source
