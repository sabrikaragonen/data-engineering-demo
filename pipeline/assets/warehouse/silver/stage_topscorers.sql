/* @bruin
name: silver.stage_topscorers
type: duckdb.sql
materialization:
  type: table
depends:
- bronze.sportmonks__stage_topscorers
@bruin */

SELECT
    id,
    (raw_json->>'stage_id')::INTEGER       AS stage_id,
    (raw_json->>'player_id')::INTEGER      AS player_id,
    (raw_json->>'type_id')::INTEGER        AS type_id,
    (raw_json->>'participant_id')::INTEGER AS team_id,
    raw_json->>'participant_type'          AS participant_type,
    (raw_json->>'position')::INTEGER       AS position,
    (raw_json->>'total')::INTEGER          AS total,
    raw_json->'player'->>'common_name'     AS player_common_name,
    raw_json->'player'->>'display_name'    AS player_display_name,
    raw_json->'player'->>'image_path'      AS player_image_path,
    raw_json->'participant'->>'name'       AS team_name,
    raw_json->'type'->>'name'             AS stat_name,
    raw_json->'type'->>'code'             AS stat_code,
    (raw_json->'season'->>'id')::INTEGER  AS season_id,
    raw_json->'season'->>'name'           AS season_name,
    _ingested_at
FROM bronze.sportmonks__stage_topscorers
