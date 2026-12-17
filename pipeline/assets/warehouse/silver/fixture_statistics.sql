/* @bruin
name: silver.fixture_statistics
type: duckdb.sql
depends:
- bronze.highlightly__match_details
- bronze.sportmonks__fixtures
- silver.stat_measure_codes_highlightly
- silver.stat_measure_codes_sportmonks
custom_checks:
- name: assert_highlightly_stat_names_mapped
  query: |-
    -- Every statistics displayName Highlightly emits should exist in the
    -- stat_measure_codes_highlightly seed; an unmapped name lands in silver with
    -- NULL measure_code and is unreachable by gold until mapped.
    -- Severity warn: the measure set has grown every era (14 -> 23 -> 40), so new
    -- names are expected - patch the seed within the 7-day re-pull window and the
    -- rows heal on the next overwrite; older stragglers need a (safe) full refresh.
    WITH stats AS (
        SELECT unnest(json_transform(raw_json::VARCHAR, '{"statistics": [{"statistics": [{"displayName": "VARCHAR"}]}]}').statistics) AS team_stats
        FROM bronze.highlightly__match_details
        WHERE json_array_length(json_extract(raw_json::VARCHAR, '$.statistics')) > 0
    )
    SELECT s.displayName AS unmapped_display_name, COUNT(*) AS n
    FROM stats, unnest(stats.team_stats.statistics) AS t(s)
    LEFT JOIN silver.stat_measure_codes_highlightly hm
        ON hm.display_name = s.displayName
    WHERE hm.display_name IS NULL
    GROUP BY 1
  count: 0
  blocking: false
@bruin */

{{ stage_fixture_changes('fixture_statistics', 'highlightly__match_details') }}

-- unique_key is a delete SCOPE, not a row identity: Highlightly stat rows
-- have no ids, and every bronze row carries a fixture's complete stat set,
-- so re-processing a fixture replaces its stats wholesale for that source.
-- measure_code is the cross-provider vocabulary (seeded per source);
-- type_id stays Sportmonks-only until gold migrates off it (#438).

-- Pre-filter and project only the statistics array BEFORE unnesting, like
-- fixture_events: full raw_json carried through the unnest OOMs a full refresh.
WITH src AS MATERIALIZED (
    SELECT
        id,
        _ingested_at,
        json_transform(raw_json::VARCHAR, '{"statistics": ["JSON"]}').statistics AS statistics
    FROM bronze.sportmonks__fixtures
    WHERE id IN ({{ changed_fixture_ids('fixture_statistics', 'sportmonks') }})

)

SELECT
    (stat->>'id')::INTEGER              AS id,
    f.id                                AS fixture_id,
    (stat->>'type_id')::INTEGER         AS type_id,
    sm.measure_code                     AS measure_code,
    (stat->>'participant_id')::INTEGER  AS team_id,
    (stat->'data'->>'value')::DOUBLE    AS value,
    stat->>'location'                   AS location,
    'sportmonks'                        AS _source,
    f._ingested_at
FROM src AS f,
unnest(f.statistics) AS t(stat)
LEFT JOIN silver.stat_measure_codes_sportmonks sm
    ON sm.type_id = (stat->>'type_id')::INTEGER

UNION ALL

-- Highlightly branch: statistics arrive as {displayName, value} pairs nested
-- per team; the measure set varies by season (14-16 measures pre-2024, up to
-- 40 from 2025, xG from 2024). An absent measure yields NO row - never zero.
-- location is derived by matching the stat block's team id to the payload's
-- homeTeam. Narrow projection first: details raw_json also carries events,
-- shots and predictions, and dragging it through the unnest OOMs full builds.
SELECT
    NULL::INTEGER            AS id,
    hs.fixture_id,
    NULL::INTEGER            AS type_id,
    hm.measure_code          AS measure_code,
    hs.team_id,
    -- value_scale lifts Highlightly's 0-1 percentage fractions to the 0-100
    -- convention Sportmonks uses, so one measure_code means one unit
    hs.value * COALESCE(hm.value_scale, 1) AS value,
    hs.location,
    'highlightly'            AS _source,
    hs._ingested_at
FROM (
    SELECT
        d.id                                             AS fixture_id,
        (team_stats->'team'->>'id')::INTEGER             AS team_id,
        (stat->>'value')::DOUBLE                         AS value,
        CASE WHEN (team_stats->'team'->>'id') = (d.home_team_id)
             THEN 'home' ELSE 'away' END                 AS location,
        stat->>'displayName'                             AS display_name,
        d._ingested_at
    FROM (
        SELECT
            id,
            _ingested_at,
            json_extract_string(raw_json, '$.homeTeam.id')                          AS home_team_id,
            json_transform(raw_json::VARCHAR, '{"statistics": ["JSON"]}').statistics AS statistics
        FROM bronze.highlightly__match_details
        WHERE id IN ({{ changed_fixture_ids('fixture_statistics', 'highlightly') }})

    ) d,
    unnest(d.statistics) AS ts(team_stats),
    unnest(json_transform(team_stats::VARCHAR, '{"statistics": ["JSON"]}').statistics) AS st(stat)
) hs
LEFT JOIN silver.stat_measure_codes_highlightly hm
    ON hm.display_name = hs.display_name

{{ replace_fixture_rows('fixture_statistics', true) }}
