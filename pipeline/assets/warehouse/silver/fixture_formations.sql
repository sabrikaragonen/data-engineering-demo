/* @bruin
name: silver.fixture_formations
type: duckdb.sql
depends:
- bronze.sportmonks__fixtures
@bruin */

{{ stage_fixture_changes('fixture_formations') }}

WITH src AS MATERIALIZED (
    SELECT *
    FROM bronze.sportmonks__fixtures
    WHERE id IN ({{ changed_fixture_ids('fixture_formations', 'sportmonks') }})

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

{{ replace_fixture_rows('fixture_formations') }}
