/* @bruin
name: gold.dim_team_side
type: duckdb.sql
materialization:
  type: table
columns:
- name: team_side_sk
  checks:
  - name: not_null
  - name: unique
- name: team_side
  checks:
  - name: not_null
custom_checks:
- name: team_side_accepted_values
  count: 0
  query: SELECT 1 FROM gold.dim_team_side WHERE team_side NOT IN ('Home', 'Away', 'Unknown Team Side', 'Not Applicable Team
    Side')
- name: assert_dimension_dummy_rows
  query: |-
    SELECT expected_sk FROM (VALUES (-1), (-2)) AS t(expected_sk)
    WHERE expected_sk NOT IN (SELECT team_side_sk FROM gold.dim_team_side)
  count: 0
@bruin */

SELECT  1 AS team_side_sk, 'Home'                   AS team_side
UNION ALL SELECT  2, 'Away'
UNION ALL SELECT -1, 'Unknown Team Side'
UNION ALL SELECT -2, 'Not Applicable Team Side'
