/* @bruin
name: silver.referees
type: duckdb.sql
materialization:
  type: table
depends:
- bronze.sportmonks__referees
- silver.referee_id_overrides
@bruin */

SELECT
    id,
    (raw_json->>'country_id')::INTEGER  AS country_id,
    (raw_json->>'city_id')::INTEGER     AS city_id,
    raw_json->>'common_name'            AS common_name,
    raw_json->>'firstname'              AS firstname,
    raw_json->>'lastname'               AS lastname,
    raw_json->>'display_name'           AS display_name,
    raw_json->>'gender'                 AS gender,
    (raw_json->>'height')::INTEGER      AS height,
    (raw_json->>'weight')::INTEGER      AS weight,
    (raw_json->>'date_of_birth')::DATE  AS date_of_birth,
    raw_json->'country'->>'name'        AS country_name,
    raw_json->'country'->>'iso2'        AS country_iso2,
    raw_json->'country'->>'fifa_name'   AS country_fifa_name,
    raw_json->>'image_path'             AS image_path,
    raw_json->'nationality'->>'name'    AS nationality_name,
    raw_json->'city'->>'name'           AS city_name,
    'sportmonks'                        AS _source,
    _ingested_at
FROM bronze.sportmonks__referees
WHERE id NOT IN (SELECT referee_id FROM silver.referee_id_overrides)
