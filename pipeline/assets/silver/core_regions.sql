/* @bruin
name: silver.core_regions
type: duckdb.sql
materialization:
  type: table
depends:
- bronze.sportmonks__core_regions
@bruin */

SELECT
    id,
    (raw_json->>'country_id')::INTEGER AS country_id,
    raw_json->>'name'                  AS name,
    _ingested_at
FROM bronze.sportmonks__core_regions
