/* @bruin
name: gold.fct_match_discussions
type: duckdb.sql
materialization:
  type: table
depends:
- gold.dim_league
- gold.dim_match
- gold.dim_persona
- silver.fixtures
- enrichment.match_discussion_responses
columns:
- name: match_sk
  checks:
  - name: not_null
- name: persona_sk
  checks:
  - name: not_null
- name: date_sk
  checks:
  - name: not_null
- name: message
  checks:
  - name: not_null
- name: league_sk
  checks:
  - name: not_null
custom_checks:
- name: unique_grain
  count: 0
  query: SELECT 1 FROM gold.fct_match_discussions GROUP BY match_sk, persona_sk HAVING count(*) > 1
@bruin */

WITH raw AS (
    SELECT
        match_id,
        season,
        round_number,
        match_name,
        generated_at,
        -- strip markdown code fence if the model wrapped output in ```json ... ```
        REGEXP_REPLACE(
            REGEXP_REPLACE(TRIM(raw_response), '^```(json)?\n?', ''),
            '\n?```$', ''
        ) AS cleaned_response
    FROM enrichment.match_discussion_responses
),
valid AS (
    SELECT * FROM raw
    WHERE json_type(TRY_CAST(cleaned_response AS JSON)) = 'ARRAY'
),
discussions AS (
    SELECT
        r.match_id,
        r.season,
        r.round_number,
        r.match_name,
        r.generated_at,
        j.value->>'persona'  AS persona_name,
        j.value->>'message'  AS message
    FROM valid r,
         json_each(r.cleaned_response::JSON) j
    WHERE json_type(j.value->'persona') = 'VARCHAR'
      AND json_type(j.value->'message') = 'VARCHAR'
      AND trim(j.value->>'message') <> ''
    QUALIFY ROW_NUMBER() OVER (PARTITION BY r.match_id, j.value->>'persona' ORDER BY r.generated_at DESC) = 1
)
SELECT
    dm.match_sk,
    dp.persona_sk,
    (year(s.generated_at) * 10000 + month(s.generated_at) * 100 + day(s.generated_at))::INTEGER AS date_sk,
    COALESCE(dl.league_sk, -1)               AS league_sk,
    s.message
FROM discussions                   s
-- Discussions are generated only for Sportmonks fixtures, so the dimension
-- lookups resolve against that source explicitly rather than by id alone.
JOIN gold.dim_match              dm ON dm.match_id    = s.match_id AND dm._source = 'sportmonks'
JOIN gold.dim_persona            dp ON dp.persona_name = s.persona_name
-- a discussion's league is the league of its match (resolved via fixtures)
LEFT JOIN silver.fixtures          fx ON fx.id          = s.match_id AND fx._source = 'sportmonks'
LEFT JOIN gold.dim_league        dl ON dl.league_id   = fx.league_id AND dl._source = 'sportmonks'
