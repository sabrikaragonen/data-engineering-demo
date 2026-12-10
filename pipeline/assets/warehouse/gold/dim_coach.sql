/* @bruin
name: gold.dim_coach
type: duckdb.sql
depends:
- silver.core_countries
- silver.fixture_coaches
columns:
- name: coach_sk
  checks:
  - name: not_null
  - name: unique
- name: coach_id
custom_checks:
- name: coach_id_not_null
  count: 0
  query: SELECT 1 FROM gold.dim_coach WHERE (coach_sk > 0) AND coach_id IS NULL
- name: coach_id_unique
  count: 0
  query: SELECT 1 FROM gold.dim_coach WHERE (coach_sk > 0) AND coach_id IS NOT NULL GROUP BY coach_id HAVING count(*) > 1
- name: assert_dimension_dummy_rows
  query: |-
    SELECT expected_sk FROM (VALUES (-1), (-2)) AS t(expected_sk)
    WHERE expected_sk NOT IN (SELECT coach_sk FROM gold.dim_coach)
  count: 0
@bruin */

-- Preserve surrogate keys already assigned to business keys.
BEGIN TRANSACTION;
CREATE SCHEMA IF NOT EXISTS gold;
CREATE TEMP TABLE next_dim_coach AS
WITH latest AS (
    SELECT DISTINCT ON (coach_id)
        coach_id,
        common_name,
        display_name,
        firstname,
        lastname,
        nationality_id,
        image_path
    FROM silver.fixture_coaches
    ORDER BY coach_id, _ingested_at DESC
),
-- src exists so _source is a real column the surrogate-key ordering can use:
-- a window ORDER BY cannot reference a SELECT alias.
src AS (
    SELECT
        l.coach_id,
        l.common_name  AS coach_name,
        l.display_name AS coach_display_name,
        l.firstname    AS coach_firstname,
        l.lastname     AS coach_lastname,
        c.name         AS coach_nationality,
        l.image_path   AS coach_image_path,
        -- fixture_coaches is a Sportmonks-only feed; Highlightly carries no
        -- coach data at all
        'sportmonks'   AS _source
    FROM latest l
    LEFT JOIN silver.core_countries c ON c.id = l.nationality_id
    WHERE l.coach_id IS NOT NULL
)
SELECT

    ROW_NUMBER() OVER (ORDER BY coach_id, _source) AS coach_sk,

    coach_id,
    coach_name,
    coach_display_name,
    coach_firstname,
    coach_lastname,
    coach_nationality,
    coach_image_path,
    _source
FROM src;

CREATE TABLE IF NOT EXISTS gold.dim_coach AS SELECT * FROM next_dim_coach WHERE false;

MERGE INTO gold.dim_coach AS t
USING (
    SELECT n.* REPLACE (n.coach_sk + keys.max_key AS coach_sk)
    FROM next_dim_coach AS n
    CROSS JOIN (SELECT coalesce(max(coach_sk), 0) AS max_key FROM gold.dim_coach WHERE coach_sk > 0) AS keys
) AS s
ON t.coach_sk > 0 AND t.coach_id IS NOT DISTINCT FROM s.coach_id AND t._source IS NOT DISTINCT FROM s._source
WHEN MATCHED THEN UPDATE SET
    coach_name = s.coach_name,
    coach_display_name = s.coach_display_name,
    coach_firstname = s.coach_firstname,
    coach_lastname = s.coach_lastname,
    coach_nationality = s.coach_nationality,
    coach_image_path = s.coach_image_path
WHEN NOT MATCHED THEN INSERT BY NAME;

DELETE FROM gold.dim_coach WHERE coach_sk IN (-1, -2);
INSERT INTO gold.dim_coach SELECT * FROM (VALUES (-1, NULL::INTEGER, 'Unknown Coach', 'Unknown Coach', 'Unknown', 'Unknown', 'Unknown Coach Nationality', NULL::VARCHAR, NULL::VARCHAR), (-2, NULL::INTEGER, 'Not Applicable Coach', 'Not Applicable Coach', 'Not Applicable', 'Not Applicable', 'Not Applicable Coach Nationality', NULL::VARCHAR, NULL::VARCHAR)) t(coach_sk, coach_id, coach_name, coach_display_name, coach_firstname, coach_lastname, coach_nationality, coach_image_path, _source);
DROP TABLE next_dim_coach;
COMMIT;
