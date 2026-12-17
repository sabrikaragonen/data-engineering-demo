/* @bruin
name: silver.fixture_events
type: duckdb.sql
depends:
- bronze.highlightly__match_details
- bronze.sportmonks__fixtures
- silver.event_types_highlightly
custom_checks:
- name: assert_highlightly_event_types_mapped
  query: |-
    -- Every event type string Highlightly emits should exist in the
    -- event_types_highlightly seed; an unmapped type lands in silver with NULL
    -- type_id/type_developer_name and is invisible to gold until mapped.
    -- Severity warn: vocabulary drift is expected provider behaviour, not
    -- corruption - patch the seed within the 7-day re-pull window and the rows
    -- heal on the next overwrite; older stragglers need a (safe) full refresh.
    WITH ev AS (
        SELECT unnest(json_transform(raw_json::VARCHAR, '{"events": [{"type": "VARCHAR"}]}').events).type AS event_type
        FROM bronze.highlightly__match_details
        WHERE json_array_length(json_extract(raw_json::VARCHAR, '$.events')) > 0
    )
    SELECT ev.event_type AS unmapped_type, COUNT(*) AS n
    FROM ev
    LEFT JOIN silver.event_types_highlightly et
        ON et.highlightly_type = ev.event_type
    WHERE et.highlightly_type IS NULL
    GROUP BY 1
  count: 0
  blocking: false
@bruin */

{{ stage_fixture_changes('fixture_events', 'highlightly__match_details') }}

-- unique_key is a delete SCOPE, not a row identity: Highlightly events carry
-- no ids, and every bronze row holds a fixture's complete event list, so
-- re-processing a fixture replaces its events wholesale for that source.

-- Project only the events array here: carrying full raw_json through the unnest
-- multiplies it per event row and OOMs a full refresh.
WITH src AS MATERIALIZED (
    SELECT
        id,
        _ingested_at,
        json_transform(raw_json::VARCHAR, '{"events": ["JSON"]}').events AS events
    FROM bronze.sportmonks__fixtures
    WHERE id IN ({{ changed_fixture_ids('fixture_events', 'sportmonks') }})

)

SELECT
    (event->>'id')::INTEGER              AS id,
    f.id                                 AS fixture_id,
    (event->>'period_id')::INTEGER       AS period_id,
    (event->>'participant_id')::INTEGER  AS team_id,
    (event->>'type_id')::INTEGER         AS type_id,
    (event->>'player_id')::INTEGER       AS player_id,
    (event->>'related_player_id')::INTEGER AS related_player_id,
    event->>'player_name'                AS player_name,
    event->>'related_player_name'        AS related_player_name,
    event->>'section'                    AS section,
    event->>'result'                     AS result,
    event->>'info'                       AS info,
    event->>'addition'                   AS addition,
    (event->>'minute')::INTEGER          AS minute,
    (event->>'extra_minute')::INTEGER    AS extra_minute,
    (event->>'injured')::BOOLEAN         AS injured,
    (event->>'on_bench')::BOOLEAN        AS on_bench,
    (event->>'sub_type_id')::INTEGER     AS sub_type_id,
    (event->>'sort_order')::INTEGER      AS sort_order,
    (event->>'rescinded')::BOOLEAN       AS rescinded,
    event->'type'->>'name'               AS type_name,
    event->'type'->>'developer_name'     AS type_developer_name,
    event->'participant'->>'name'        AS team_name,
    'sportmonks'                         AS _source,
    f._ingested_at
FROM src AS f,
unnest(f.events) AS t(event)

UNION ALL

-- Highlightly branch: events are strings mapped onto the Sportmonks type
-- vocabulary via the event_types_highlightly seed (the four VAR variants
-- land as type VAR with the detail in addition/info, matching the Sportmonks
-- lower()-matched sub-type convention). Substitutions: player = coming on,
-- substituted = going off (its id arrives in assistingPlayerId); goals:
-- assist -> related player. sort_order is the payload array ordinal - the
-- provider's ordering notion, like Sportmonks' family ordinal, not a global
-- timeline position.
SELECT
    NULL::INTEGER                                     AS id,
    h.fixture_id,
    NULL::INTEGER                                     AS period_id,
    (h.event->'team'->>'id')::INTEGER                 AS team_id,
    et.type_id                                        AS type_id,
    (h.event->>'playerId')::INTEGER                   AS player_id,
    (h.event->>'assistingPlayerId')::INTEGER          AS related_player_id,
    h.event->>'player'                                AS player_name,
    COALESCE(h.event->>'assist', h.event->>'substituted') AS related_player_name,
    NULL::VARCHAR                                     AS section,
    NULL::VARCHAR                                     AS result,
    et.info                                           AS info,
    et.addition                                       AS addition,
    TRY_CAST(split_part(h.event->>'time', '+', 1) AS INTEGER) AS minute,
    TRY_CAST(NULLIF(split_part(h.event->>'time', '+', 2), '') AS INTEGER) AS extra_minute,
    NULL::BOOLEAN                                     AS injured,
    NULL::BOOLEAN                                     AS on_bench,
    NULL::INTEGER                                     AS sub_type_id,
    h.ord::INTEGER                                    AS sort_order,
    NULL::BOOLEAN                                     AS rescinded,
    et.type_name                                      AS type_name,
    et.type_developer_name                            AS type_developer_name,
    h.event->'team'->>'name'                          AS team_name,
    'highlightly'                                     AS _source,
    h._ingested_at
FROM (
    SELECT
        d.id            AS fixture_id,
        d._ingested_at,
        d.events[g.ord] AS event,
        g.ord
    FROM (
        SELECT
            id,
            _ingested_at,
            json_transform(raw_json::VARCHAR, '{"events": ["JSON"]}').events AS events
        FROM bronze.highlightly__match_details
        WHERE id IN ({{ changed_fixture_ids('fixture_events', 'highlightly') }})

    ) d,
    generate_series(1, len(d.events)) AS g(ord)
) h
LEFT JOIN silver.event_types_highlightly et
    ON et.highlightly_type = (h.event->>'type')
-- The provider occasionally publishes a fixture's events twice (52 fixtures,
-- 66 surplus rows). Identical rows differ only by their position in the array,
-- so the first occurrence is kept. A real match cannot contain two identical
-- events - the same player cannot score twice in the same minute - so this
-- removes duplication without risking a genuine event.
QUALIFY ROW_NUMBER() OVER (
    PARTITION BY h.fixture_id,
                 (h.event->>'type'),
                 (h.event->>'playerId'),
                 (h.event->'team'->>'id'),
                 (h.event->>'time'),
                 (h.event->>'substituted'),
                 (h.event->>'assist')
    -- assist and substituted MUST stay in the key. A looser key merged two
    -- genuine goals: Fofana scored twice around minute 90 for Fatih
    -- Karagümrük and the provider stamps both as minute 90, so dropping the
    -- assist made them indistinguishable and cost the match a goal. Only rows
    -- identical in every published field are treated as duplicates.
    ORDER BY h.ord
) = 1

{{ replace_fixture_rows('fixture_events', true) }}
