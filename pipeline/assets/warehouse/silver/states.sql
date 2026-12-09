/* @bruin
name: silver.states
type: duckdb.sql
materialization:
  type: table
depends:
- bronze.sportmonks__states
@bruin */

SELECT
    id,
    raw_json->>'state'          AS state_code,
    raw_json->>'name'           AS name,
    raw_json->>'short_name'     AS short_name,
    raw_json->>'developer_name' AS developer_name,
    _ingested_at
FROM bronze.sportmonks__states
