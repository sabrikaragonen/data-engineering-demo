/* @bruin
name: gold.dim_opponent_team
type: duckdb.sql
materialization:
  type: view
depends:
- gold.dim_team
columns:
- name: opponent_team_sk
  checks:
  - name: not_null
  - name: unique
- name: opponent_team_name
  checks:
  - name: not_null
@bruin */

SELECT
    team_sk           AS opponent_team_sk,
    team_id           AS opponent_team_id,
    team_name         AS opponent_team_name,
    team_code         AS opponent_team_code,
    team_short_name   AS opponent_team_short_name,
    team_country      AS opponent_team_country,
    team_founded_year AS opponent_team_founded_year,
    team_logo         AS opponent_team_logo,
    _source           AS _source
FROM gold.dim_team
