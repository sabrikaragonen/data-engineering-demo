/* @bruin
name: silver.rivals
type: duckdb.sql
materialization:
  type: table
depends:
- bronze.sportmonks__rivals
@bruin */

SELECT
    id,
    (raw_json->>'team_id')::INTEGER  AS team_id,
    (raw_json->>'rival_id')::INTEGER AS rival_id,
    (raw_json->>'sport_id')::INTEGER AS sport_id,
    raw_json->'team'->>'name'        AS team_name,
    raw_json->'team'->>'image_path'  AS team_image_path,
    raw_json->'rival'->>'name'       AS rival_name,
    raw_json->'rival'->>'image_path' AS rival_image_path,
    _ingested_at
FROM bronze.sportmonks__rivals
