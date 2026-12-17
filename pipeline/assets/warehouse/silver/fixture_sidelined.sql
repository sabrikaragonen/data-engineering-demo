/* @bruin
name: silver.fixture_sidelined
type: duckdb.sql
depends:
- bronze.sportmonks__fixtures
@bruin */

{{ stage_fixture_changes('fixture_sidelined') }}

WITH src AS MATERIALIZED (
    SELECT *
    FROM bronze.sportmonks__fixtures
    WHERE id IN ({{ changed_fixture_ids('fixture_sidelined', 'sportmonks') }})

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

{{ replace_fixture_rows('fixture_sidelined') }}
