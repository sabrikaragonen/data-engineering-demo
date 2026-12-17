/* @bruin
name: silver.fixture_lineups
type: duckdb.sql
depends:
- bronze.sportmonks__fixtures
custom_checks:
- name: assert_fixture_lineups_eleven_starters
  query: |-
    -- At most eleven starters per team per fixture.
    -- More means a reissued lineup left its superseded rows behind: gold ranks a
    -- pre-match starter above the bench row that replaced them, so the XI grows
    -- past eleven and can field two goalkeepers.
    -- Fewer is not asserted - Sportmonks ships the occasional ten-man lineup.
    SELECT fixture_id, team_id, count(*) AS starter_rows
    FROM silver.fixture_lineups
    WHERE type_id = 11
    GROUP BY fixture_id, team_id
    HAVING count(*) > 11
  count: 0
@bruin */

{{ stage_fixture_changes('fixture_lineups') }}

-- unique_key is a delete SCOPE, not a row identity: one bronze row carries a
-- fixture's complete lineup, so re-processing it replaces the whole thing.
-- Sportmonks publishes a provisional XI before kick-off and reissues the
-- confirmed one under NEW lineup ids, so keying on the lineup id would leave
-- every superseded row behind. Gold picks type_id 11 over 12 per player, so a
-- leftover pre-match starter outranks the bench row that replaced them and the
-- match shows more than eleven starters — two goalkeepers included.
WITH src AS MATERIALIZED (
    SELECT *
    FROM bronze.sportmonks__fixtures
    WHERE id IN ({{ changed_fixture_ids('fixture_lineups', 'sportmonks') }})

)

SELECT
    (lu->>'id')::BIGINT               AS id,
    f.id                              AS fixture_id,
    (lu->>'player_id')::INTEGER       AS player_id,
    (lu->>'team_id')::INTEGER         AS team_id,
    (lu->>'position_id')::INTEGER     AS position_id,
    (lu->>'type_id')::INTEGER         AS type_id,
    lu->>'player_name'                AS player_name,
    (lu->>'jersey_number')::INTEGER   AS jersey_number,
    lu->>'formation_field'            AS formation_field,
    (lu->>'formation_position')::INTEGER AS formation_position,
    lu->'type'->>'name'                  AS type_name,
    lu->'position'->>'name'              AS position_name,
    lu->'position'->>'code'              AS position_code,
    lu->'detailedposition'->>'name'      AS detailed_position_name,
    -- Embedded player biography. This is the warehouse's only source of player
    -- attributes: /players was dropped from the manifest because it cannot be
    -- paged inside the provider's hourly request budget, and every field it
    -- carried is repeated here on each appearance. Country and nationality
    -- arrive as ids only, so dim_player resolves the names via core_countries.
    (lu->'player'->>'country_id')::INTEGER           AS player_country_id,
    (lu->'player'->>'nationality_id')::INTEGER       AS player_nationality_id,
    (lu->'player'->>'city_id')::INTEGER              AS player_city_id,
    (lu->'player'->>'detailed_position_id')::INTEGER AS player_detailed_position_id,
    lu->'player'->>'firstname'                       AS player_firstname,
    lu->'player'->>'lastname'                        AS player_lastname,
    lu->'player'->>'common_name'                     AS player_common_name,
    lu->'player'->>'display_name'                    AS player_display_name,
    lu->'player'->>'image_path'                      AS player_image_path,
    lu->'player'->>'gender'                          AS player_gender,
    (lu->'player'->>'date_of_birth')::DATE           AS player_date_of_birth,
    (lu->'player'->>'height')::INTEGER               AS player_height,
    (lu->'player'->>'weight')::INTEGER               AS player_weight,
    f._ingested_at
FROM src AS f,
unnest(json_transform(f.raw_json::VARCHAR, '{"lineups": ["JSON"]}').lineups) AS t(lu)
WHERE json_array_length(json_extract(f.raw_json::VARCHAR, '$.lineups')) > 0

{{ replace_fixture_rows('fixture_lineups') }}
