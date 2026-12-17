/* @bruin
name: silver.fixture_coaches
type: duckdb.sql
depends:
- bronze.sportmonks__fixtures
custom_checks:
- name: assert_fixture_coaches_one_per_team
  query: |-
    -- At most one match-day coach per team per fixture.
    -- More means a coach change left the outgoing coach behind, which fans out
    -- every gold fact joining coaches on (fixture_id, team_id).
    SELECT fixture_id, team_id, count(*) AS coach_count
    FROM silver.fixture_coaches
    GROUP BY fixture_id, team_id
    HAVING count(*) > 1
  count: 0
@bruin */

{{ stage_fixture_changes('fixture_coaches') }}

-- Match-day coach per team per fixture. The key is the grain, not the coach:
-- when a club changes coach the replacement arrives under a new coach_id, so
-- keying on it would leave the outgoing coach behind and fan out every gold
-- fact that joins coaches on (fixture_id, team_id).
WITH src AS MATERIALIZED (
    SELECT *
    FROM bronze.sportmonks__fixtures
    WHERE id IN ({{ changed_fixture_ids('fixture_coaches', 'sportmonks') }})

)

SELECT
    (c->>'id')::INTEGER                     AS coach_id,
    f.id                                    AS fixture_id,
    (c->'meta'->>'participant_id')::INTEGER AS team_id,
    c->>'common_name'                       AS common_name,
    c->>'display_name'                      AS display_name,
    c->>'firstname'                         AS firstname,
    c->>'lastname'                          AS lastname,
    (c->>'country_id')::INTEGER             AS country_id,
    (c->>'nationality_id')::INTEGER         AS nationality_id,
    c->>'image_path'                        AS image_path,
    f._ingested_at
FROM src AS f,
unnest(json_transform(f.raw_json::VARCHAR, '{"coaches": ["JSON"]}').coaches) AS t(c)
WHERE json_array_length(json_extract(f.raw_json::VARCHAR, '$.coaches')) > 0

{{ replace_fixture_rows('fixture_coaches') }}
