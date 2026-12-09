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
- silver.llm_match_discussions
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

SELECT
    dm.match_sk,
    dp.persona_sk,
    (year(s.generated_at) * 10000 + month(s.generated_at) * 100 + day(s.generated_at))::INTEGER AS date_sk,
    COALESCE(dl.league_sk, -1)               AS league_sk,
    s.message
FROM silver.llm_match_discussions  s
-- Discussions are generated only for Sportmonks fixtures, so the dimension
-- lookups resolve against that source explicitly rather than by id alone.
JOIN gold.dim_match              dm ON dm.match_id    = s.match_id AND dm._source = 'sportmonks'
JOIN gold.dim_persona            dp ON dp.persona_name = s.persona_name
-- a discussion's league is the league of its match (resolved via fixtures)
LEFT JOIN silver.fixtures          fx ON fx.id          = s.match_id AND fx._source = 'sportmonks'
LEFT JOIN gold.dim_league        dl ON dl.league_id   = fx.league_id AND dl._source = 'sportmonks'
