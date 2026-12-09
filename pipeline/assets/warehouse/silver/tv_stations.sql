/* @bruin
name: silver.tv_stations
type: duckdb.sql
materialization:
  type: table
depends:
- bronze.sportmonks__tv_stations
@bruin */

SELECT
    id,
    raw_json->>'name'                  AS name,
    raw_json->>'url'                   AS url,
    raw_json->>'image_path'            AS image_path,
    raw_json->>'type'                  AS type,
    (raw_json->>'related_id')::INTEGER AS related_id,
    _ingested_at
FROM bronze.sportmonks__tv_stations
