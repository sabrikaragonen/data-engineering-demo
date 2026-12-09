/* @bruin
name: silver.fixture_sidelined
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
    (sl->>'id')::INTEGER             AS id,
    f.id                             AS fixture_id,
    (sl->>'participant_id')::INTEGER AS team_id,
    (sl->>'player_id')::INTEGER      AS player_id,
    (sl->>'type_id')::INTEGER        AS type_id,
    f._ingested_at
FROM src AS f,
unnest(json_transform(f.raw_json::VARCHAR, '{"sidelined": ["JSON"]}').sidelined) AS t(sl)
WHERE json_array_length(json_extract(f.raw_json::VARCHAR, '$.sidelined')) > 0
