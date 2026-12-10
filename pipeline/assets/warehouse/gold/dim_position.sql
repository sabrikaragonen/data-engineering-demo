/* @bruin
name: gold.dim_position
type: duckdb.sql
depends:
- silver.fixture_lineups
columns:
- name: position_sk
  checks:
  - name: not_null
  - name: unique
- name: position_name
  checks:
  - name: not_null
  - name: unique
custom_checks:
- name: assert_dimension_dummy_rows
  query: |-
    SELECT expected_sk FROM (VALUES (-1), (-2)) AS t(expected_sk)
    WHERE expected_sk NOT IN (SELECT position_sk FROM gold.dim_position)
  count: 0
@bruin */

-- Preserve surrogate keys already assigned to business keys.
BEGIN TRANSACTION;
CREATE SCHEMA IF NOT EXISTS gold;
CREATE TEMP TABLE next_dim_position AS
WITH position_counts AS (
    SELECT
        detailed_position_name,
        position_name,
        COUNT(*) AS n
    FROM silver.fixture_lineups
    WHERE detailed_position_name IS NOT NULL AND position_name IS NOT NULL
    GROUP BY 1, 2
),
dominant AS (
    SELECT DISTINCT ON (detailed_position_name)
        detailed_position_name,
        position_name AS position_group
    FROM position_counts
    ORDER BY detailed_position_name, n DESC
)
SELECT

    ROW_NUMBER() OVER (ORDER BY detailed_position_name) AS position_sk,

    detailed_position_name AS position_name,
    CASE detailed_position_name
        WHEN 'Goalkeeper'         THEN 'GK'
        WHEN 'Centre Back'        THEN 'CB'
        WHEN 'Left Back'          THEN 'LB'
        WHEN 'Right Back'         THEN 'RB'
        WHEN 'Defensive Midfield' THEN 'DM'
        WHEN 'Central Midfield'   THEN 'CM'
        WHEN 'Attacking Midfield' THEN 'AM'
        WHEN 'Left Midfield'      THEN 'LM'
        WHEN 'Right Midfield'     THEN 'RM'
        WHEN 'Left Wing'          THEN 'LW'
        WHEN 'Right Wing'         THEN 'RW'
        WHEN 'Attacker'           THEN 'ST'
        WHEN 'Centre Forward'     THEN 'CF'
    END                    AS position_short_code,
    position_group
FROM dominant;

CREATE TABLE IF NOT EXISTS gold.dim_position AS SELECT * FROM next_dim_position WHERE false;

MERGE INTO gold.dim_position AS t
USING (
    SELECT n.* REPLACE (n.position_sk + keys.max_key AS position_sk)
    FROM next_dim_position AS n
    CROSS JOIN (SELECT coalesce(max(position_sk), 0) AS max_key FROM gold.dim_position WHERE position_sk > 0) AS keys
) AS s
ON t.position_sk > 0 AND t.position_name IS NOT DISTINCT FROM s.position_name
WHEN MATCHED THEN UPDATE SET
    position_short_code = s.position_short_code,
    position_group = s.position_group
WHEN NOT MATCHED THEN INSERT BY NAME;

DELETE FROM gold.dim_position WHERE position_sk IN (-1, -2);
INSERT INTO gold.dim_position SELECT * FROM (VALUES (-1, 'Unknown', 'UNK', 'Unknown Position Group'), (-2, 'Not Applicable', 'N/A', 'Not Applicable Position Group')) t(position_sk, position_name, position_short_code, position_group);
DROP TABLE next_dim_position;
COMMIT;
