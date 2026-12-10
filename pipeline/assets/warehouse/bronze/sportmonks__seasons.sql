/* @bruin
name: bronze.sportmonks__seasons
type: duckdb.sql
materialization:
  type: table
depends:
  - bronze.sportmonks__league
custom_checks:
- name: sportmonks__seasons_freshness
  query: SELECT 1 FROM bronze.sportmonks__seasons HAVING coalesce(max(_ingested_at) < current_timestamp - INTERVAL '49 hours',
    true)
  count: 0
@bruin */

SELECT
    (season.value->>'id')::BIGINT AS id,
    season.value AS raw_json,
    NULL::INTEGER AS _season_id,
    NULL::DATE AS _fixture_date,
    league._league_id,
    league._ingested_at
FROM bronze.sportmonks__league AS league,
LATERAL json_each(league.raw_json, '$.seasons') AS season
WHERE TRY_CAST(left(season.value->>'name', 4) AS INTEGER) >= 2010
