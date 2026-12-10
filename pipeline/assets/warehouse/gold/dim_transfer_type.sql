/* @bruin
name: gold.dim_transfer_type
type: duckdb.sql
materialization:
  type: table
columns:
- name: transfer_type_sk
  checks:
  - name: not_null
  - name: unique
- name: transfer_type_name
  checks:
  - name: not_null
- name: transfer_direction
  checks:
  - name: not_null
custom_checks:
- name: transfer_direction_accepted_values
  count: 0
  query: SELECT 1 FROM gold.dim_transfer_type WHERE transfer_direction NOT IN ('Incoming', 'Outgoing', 'Unknown', 'Not Applicable')
- name: assert_dimension_dummy_rows
  query: |-
    SELECT expected_sk FROM (VALUES (-1), (-2)) AS t(expected_sk)
    WHERE expected_sk NOT IN (SELECT transfer_type_sk FROM gold.dim_transfer_type)
  count: 0
@bruin */

-- Transfer mechanism + direction in one mini-dimension. transfer_type_name is
-- the label (e.g. "Permanent Signing"); transfer_direction is the In/Out split.
SELECT  1 AS transfer_type_sk, 'Permanent Signing'   AS transfer_type_name, 'Incoming' AS transfer_direction
UNION ALL SELECT  2, 'Permanent Sale',     'Outgoing'
UNION ALL SELECT  3, 'Free Signing',       'Incoming'
UNION ALL SELECT  4, 'Free Departure',     'Outgoing'
UNION ALL SELECT  5, 'Loan In',            'Incoming'
UNION ALL SELECT  6, 'Loan Out',           'Outgoing'
UNION ALL SELECT  7, 'Returning from Loan','Incoming'
UNION ALL SELECT  8, 'Loan Spell Ended',   'Outgoing'
UNION ALL SELECT  9, 'Retirement',         'Outgoing'
UNION ALL SELECT -1, 'Unknown',            'Unknown'
UNION ALL SELECT -2, 'Not Applicable',     'Not Applicable'
