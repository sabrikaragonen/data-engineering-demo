/* @bruin
name: silver.fixture_formations
type: duckdb.sql
materialization:
  type: table
depends:
- bronze.sportmonks__fixtures
@bruin */

WITH src AS MATERIALIZED (
    SELECT *
    FROM bronze.sportmonks__fixtures

)

SELECT
    (fm->>'id')::INTEGER             AS id,
    f.id                             AS fixture_id,
    (fm->>'participant_id')::INTEGER AS team_id,
    fm->>'formation'                 AS formation,
    fm->>'location'                  AS location,
    f._ingested_at
FROM src AS f,
unnest(json_transform(f.raw_json::VARCHAR, '{"formations": ["JSON"]}').formations) AS t(fm)
WHERE json_array_length(json_extract(f.raw_json::VARCHAR, '$.formations')) > 0
