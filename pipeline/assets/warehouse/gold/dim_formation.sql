/* @bruin
name: gold.dim_formation
type: duckdb.sql
depends:
- silver.fixture_formations
columns:
- name: formation_sk
  checks:
  - name: not_null
  - name: unique
custom_checks:
- name: assert_dimension_dummy_rows
  query: |-
    SELECT expected_sk FROM (VALUES (-1), (-2)) AS t(expected_sk)
    WHERE expected_sk NOT IN (SELECT formation_sk FROM gold.dim_formation)
  count: 0
@bruin */

-- Preserve surrogate keys already assigned to business keys.
BEGIN TRANSACTION;
CREATE SCHEMA IF NOT EXISTS gold;
CREATE TEMP TABLE next_dim_formation AS
WITH formations AS (
    SELECT DISTINCT formation
    FROM silver.fixture_formations
    WHERE formation IS NOT NULL
)
SELECT

    ROW_NUMBER() OVER (ORDER BY formation) AS formation_sk,

    formation
FROM formations;

CREATE TABLE IF NOT EXISTS gold.dim_formation AS SELECT * FROM next_dim_formation WHERE false;

MERGE INTO gold.dim_formation AS t
USING (
    SELECT n.* REPLACE (n.formation_sk + keys.max_key AS formation_sk)
    FROM next_dim_formation AS n
    CROSS JOIN (SELECT coalesce(max(formation_sk), 0) AS max_key FROM gold.dim_formation WHERE formation_sk > 0) AS keys
) AS s
ON t.formation_sk > 0 AND t.formation IS NOT DISTINCT FROM s.formation
WHEN MATCHED THEN UPDATE SET
    formation = s.formation
WHEN NOT MATCHED THEN INSERT BY NAME;

INSERT INTO gold.dim_formation SELECT * FROM (VALUES (-1, 'Unknown'), (-2, 'Not Applicable')) t(formation_sk, formation) WHERE t.formation_sk NOT IN (SELECT formation_sk FROM gold.dim_formation);
DROP TABLE next_dim_formation;
COMMIT;
