/* @bruin
name: silver.core_continents
type: duckdb.sql
materialization:
  type: table
depends:
- bronze.ingest
@bruin */

SELECT
    id,
    raw_json->>'name' AS name,
    raw_json->>'code' AS code,
    _ingested_at
FROM bronze.sportmonks__core_continents
