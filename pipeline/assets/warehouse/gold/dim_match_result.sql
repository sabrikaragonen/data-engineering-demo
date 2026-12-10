/* @bruin
name: gold.dim_match_result
type: duckdb.sql
materialization:
  type: table
columns:
- name: match_result_sk
  checks:
  - name: not_null
  - name: unique
- name: match_result
  checks:
  - name: not_null
custom_checks:
- name: match_result_accepted_values
  count: 0
  query: SELECT 1 FROM gold.dim_match_result WHERE match_result NOT IN ('Win', 'Draw', 'Loss', 'Pending', 'Unknown Match Result',
    'Not Applicable Match Result')
- name: assert_dimension_dummy_rows
  query: |-
    SELECT expected_sk FROM (VALUES (-1), (-2)) AS t(expected_sk)
    WHERE expected_sk NOT IN (SELECT match_result_sk FROM gold.dim_match_result)
  count: 0
@bruin */

SELECT  1 AS match_result_sk, 'Win'                      AS match_result
UNION ALL SELECT  2, 'Draw'
UNION ALL SELECT  3, 'Loss'
UNION ALL SELECT  4, 'Pending'
UNION ALL SELECT -1, 'Unknown Match Result'
UNION ALL SELECT -2, 'Not Applicable Match Result'
