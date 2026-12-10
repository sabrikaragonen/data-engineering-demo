/* @bruin
name: gold.dim_referee
type: duckdb.sql
depends:
- silver.fixture_referees
- silver.referee_name_aliases
- silver.referees
columns:
- name: referee_sk
  checks:
  - name: not_null
  - name: unique
- name: referee_key
- name: referee_id
custom_checks:
- name: referee_key_not_null
  count: 0
  query: SELECT 1 FROM gold.dim_referee WHERE (referee_sk > 0) AND referee_key IS NULL
- name: referee_id_not_null
  count: 0
  query: SELECT 1 FROM gold.dim_referee WHERE (referee_sk > 0 AND _source = 'sportmonks') AND referee_id IS NULL
- name: referee_id_unique
  count: 0
  query: SELECT 1 FROM gold.dim_referee WHERE (referee_sk > 0 AND _source = 'sportmonks') AND referee_id IS NOT NULL GROUP
    BY referee_id HAVING count(*) > 1
- name: unique_grain
  count: 0
  query: SELECT 1 FROM gold.dim_referee WHERE referee_sk > 0 GROUP BY referee_key, _source HAVING count(*) > 1
- name: assert_dimension_dummy_rows
  query: |-
    SELECT expected_sk FROM (VALUES (-1), (-2)) AS t(expected_sk)
    WHERE expected_sk NOT IN (SELECT referee_sk FROM gold.dim_referee)
  count: 0
@bruin */

-- Preserve surrogate keys already assigned to business keys.
BEGIN TRANSACTION;
CREATE SCHEMA IF NOT EXISTS gold;
CREATE TEMP TABLE next_dim_referee AS
WITH from_referees AS (
    SELECT DISTINCT ON (id)
        id           AS referee_id,
        common_name  AS referee_common_name,
        firstname    AS referee_firstname,
        lastname     AS referee_lastname,
        display_name AS referee_display_name,
        country_name AS referee_nationality,
        image_path   AS referee_image_path,
        _source
    FROM silver.referees
    WHERE id IS NOT NULL
    ORDER BY id, _ingested_at DESC
),
from_fixtures AS (
    SELECT DISTINCT ON (referee_id)
        referee_id,
        referee_common_name,
        referee_firstname,
        referee_lastname,
        referee_display_name,
        NULL::VARCHAR AS referee_nationality,
        referee_image_path,
        _source
    FROM silver.fixture_referees
    WHERE referee_id IS NOT NULL
      AND referee_id NOT IN (SELECT referee_id FROM from_referees)
    ORDER BY referee_id, _ingested_at DESC
),
-- Highlightly names its officials but mints no referee id, so the name IS the
-- identity there. Spellings drift, so they are folded through an alias seed
-- first - otherwise one official becomes two dimension members.
from_highlightly AS (
    SELECT DISTINCT ON (canonical_name)
        NULL::INTEGER  AS referee_id,
        canonical_name AS referee_common_name,
        NULL::VARCHAR  AS referee_firstname,
        NULL::VARCHAR  AS referee_lastname,
        canonical_name AS referee_display_name,
        referee_nationality,
        NULL::VARCHAR  AS referee_image_path,
        _source
    FROM (
        SELECT
            COALESCE(a.canonical_name, fr.referee_name) AS canonical_name,
            fr.referee_nationality,
            fr._source,
            fr._ingested_at
        FROM silver.fixture_referees fr
        LEFT JOIN silver.referee_name_aliases a ON a.alias_name = fr.referee_name
        WHERE fr._source = 'highlightly'
          AND fr.referee_name IS NOT NULL
    )
    ORDER BY canonical_name, _ingested_at DESC
),
combined AS (
    SELECT * FROM from_referees
    UNION ALL
    SELECT * FROM from_fixtures
    UNION ALL
    SELECT * FROM from_highlightly
),
keyed AS (
    -- The durable key a merge can rely on: a provider id where one exists,
    -- the official's canonical name where the provider mints none.
    SELECT *, COALESCE(referee_id::VARCHAR, referee_common_name) AS referee_key
    FROM combined
)
SELECT

    ROW_NUMBER() OVER (ORDER BY referee_key, _source) AS referee_sk,

    referee_id,
    referee_common_name,
    referee_firstname,
    referee_lastname,
    referee_display_name,
    referee_nationality,
    referee_image_path,
    _source,
    referee_key
FROM keyed;

CREATE TABLE IF NOT EXISTS gold.dim_referee AS SELECT * FROM next_dim_referee WHERE false;

MERGE INTO gold.dim_referee AS t
USING (
    SELECT n.* REPLACE (n.referee_sk + keys.max_key AS referee_sk)
    FROM next_dim_referee AS n
    CROSS JOIN (SELECT coalesce(max(referee_sk), 0) AS max_key FROM gold.dim_referee WHERE referee_sk > 0) AS keys
) AS s
ON t.referee_sk > 0 AND t.referee_key IS NOT DISTINCT FROM s.referee_key AND t._source IS NOT DISTINCT FROM s._source
WHEN MATCHED THEN UPDATE SET
    referee_common_name = s.referee_common_name,
    referee_firstname = s.referee_firstname,
    referee_lastname = s.referee_lastname,
    referee_display_name = s.referee_display_name,
    referee_nationality = s.referee_nationality,
    referee_image_path = s.referee_image_path
WHEN NOT MATCHED THEN INSERT BY NAME;

DELETE FROM gold.dim_referee WHERE referee_sk IN (-1, -2);
INSERT INTO gold.dim_referee SELECT * FROM (VALUES (-1, NULL::INTEGER, 'Unknown Referee', 'Unknown', 'Unknown', 'Unknown Referee', 'Unknown Referee Nationality', NULL::VARCHAR, NULL::VARCHAR, NULL::VARCHAR), (-2, NULL::INTEGER, 'Not Applicable Referee', 'Not Applicable', 'Not Applicable', 'Not Applicable Referee', 'Not Applicable Referee Nationality', NULL::VARCHAR, NULL::VARCHAR, NULL::VARCHAR)) t(referee_sk, referee_id, referee_common_name, referee_firstname, referee_lastname, referee_display_name, referee_nationality, referee_image_path, _source, referee_key);
DROP TABLE next_dim_referee;
COMMIT;
