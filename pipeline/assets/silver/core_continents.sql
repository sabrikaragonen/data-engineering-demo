/* @bruin
name: silver.core_continents
type: duckdb.sql
materialization:
  type: table
depends:
- bronze.sportmonks__core_continents
@bruin */

SELECT
    id,
    raw_json->>'name' AS name,
    raw_json->>'code' AS code,
    _ingested_at
FROM bronze.sportmonks__core_continents
