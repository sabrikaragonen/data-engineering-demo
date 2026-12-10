/* @bruin
name: gold.dim_transfer_status
type: duckdb.sql
materialization:
  type: table
columns:
- name: transfer_status_sk
  checks:
  - name: not_null
  - name: unique
- name: transfer_status
  checks:
  - name: not_null
custom_checks:
- name: transfer_status_accepted_values
  count: 0
  query: SELECT 1 FROM gold.dim_transfer_status WHERE transfer_status NOT IN ('Completed', 'Pending', 'Unknown Transfer Status',
    'Not Applicable Transfer Status')
- name: assert_dimension_dummy_rows
  query: |-
    SELECT expected_sk FROM (VALUES (-1), (-2)) AS t(expected_sk)
    WHERE expected_sk NOT IN (SELECT transfer_status_sk FROM gold.dim_transfer_status)
  count: 0
@bruin */

-- Deal state of a transfer.
SELECT  1 AS transfer_status_sk, 'Completed'                     AS transfer_status
UNION ALL SELECT  2, 'Pending'
UNION ALL SELECT -1, 'Unknown Transfer Status'
UNION ALL SELECT -2, 'Not Applicable Transfer Status'
