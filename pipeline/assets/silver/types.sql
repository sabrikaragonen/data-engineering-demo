/* @bruin
name: silver.types
type: duckdb.sql
materialization:
  type: table
depends:
- bronze.sportmonks__types
@bruin */

SELECT
    id,
    raw_json->>'name'           AS name,
    raw_json->>'code'           AS code,
    raw_json->>'developer_name' AS developer_name,
    raw_json->>'model_type'     AS model_type,
    raw_json->>'stat_group'     AS stat_group,
    _ingested_at
FROM bronze.sportmonks__types
