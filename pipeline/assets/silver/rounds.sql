/* @bruin
name: silver.rounds
type: duckdb.sql
materialization:
  type: table
depends:
- bronze.sportmonks__rounds
@bruin */

SELECT
    id,
    (raw_json->>'league_id')::INTEGER            AS league_id,
    (raw_json->>'season_id')::INTEGER            AS season_id,
    (raw_json->>'stage_id')::INTEGER             AS stage_id,
    raw_json->>'name'                            AS name,
    (raw_json->>'finished')::BOOLEAN             AS finished,
    (raw_json->>'is_current')::BOOLEAN           AS is_current,
    (raw_json->>'starting_at')::DATE             AS starting_at,
    (raw_json->>'ending_at')::DATE               AS ending_at,
    (raw_json->>'games_in_current_week')::BOOLEAN AS games_in_current_week,
    _ingested_at
FROM bronze.sportmonks__rounds
