/* @bruin
name: silver.venues
type: duckdb.sql
materialization:
  type: table
depends:
- bronze.sportmonks__venues
@bruin */

SELECT
    id,
    (raw_json->>'country_id')::INTEGER    AS country_id,
    (raw_json->>'city_id')::INTEGER       AS city_id,
    raw_json->>'name'                     AS name,
    raw_json->>'address'                  AS address,
    raw_json->>'zipcode'                  AS zipcode,
    raw_json->>'city_name'                AS city_name,
    raw_json->>'surface'                  AS surface,
    (raw_json->>'capacity')::INTEGER      AS capacity,
    (raw_json->>'latitude')::DOUBLE       AS latitude,
    (raw_json->>'longitude')::DOUBLE      AS longitude,
    (raw_json->>'national_team')::BOOLEAN AS national_team,
    raw_json->>'image_path'               AS image_path,
    raw_json->'country'->>'name'          AS country_name,
    'sportmonks'                          AS _source,
    _ingested_at
FROM bronze.sportmonks__venues
