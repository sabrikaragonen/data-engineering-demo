/* @bruin
name: gold.dim_stadium
type: duckdb.sql
depends:
- silver.fixtures
- silver.canonical_venue_id
- silver.venues
columns:
- name: stadium_sk
  checks:
  - name: not_null
  - name: unique
- name: stadium_key
- name: stadium_id
custom_checks:
- name: stadium_key_not_null
  count: 0
  query: SELECT 1 FROM gold.dim_stadium WHERE (stadium_sk > 0) AND stadium_key IS NULL
- name: stadium_id_not_null
  count: 0
  query: SELECT 1 FROM gold.dim_stadium WHERE (stadium_sk > 0 AND _source = 'sportmonks') AND stadium_id IS NULL
- name: stadium_id_unique
  count: 0
  query: SELECT 1 FROM gold.dim_stadium WHERE (stadium_sk > 0 AND _source = 'sportmonks') AND stadium_id IS NOT NULL GROUP
    BY stadium_id HAVING count(*) > 1
- name: unique_grain
  count: 0
  query: SELECT 1 FROM gold.dim_stadium WHERE stadium_sk > 0 GROUP BY stadium_key, _source HAVING count(*) > 1
- name: assert_dimension_dummy_rows
  query: |-
    SELECT expected_sk FROM (VALUES (-1), (-2)) AS t(expected_sk)
    WHERE expected_sk NOT IN (SELECT stadium_sk FROM gold.dim_stadium)
  count: 0
@bruin */

-- Preserve surrogate keys already assigned to business keys.
BEGIN TRANSACTION;
CREATE SCHEMA IF NOT EXISTS gold;
CREATE TEMP TABLE next_dim_stadium AS
WITH from_venues AS (
    SELECT DISTINCT ON (id)
        id           AS venue_id,
        name,
        address,
        city_name    AS city,
        country_name AS country,
        surface,
        capacity,
        latitude,
        longitude,
        image_path,
        _source
    FROM silver.venues
    WHERE id IS NOT NULL
    ORDER BY id, _ingested_at DESC
),
from_fixtures AS (
    SELECT DISTINCT
        venue_id,
        venue_name    AS name,
        NULL          AS address,
        venue_city    AS city,
        NULL          AS country,
        venue_surface AS surface,
        venue_capacity AS capacity,
        NULL::DOUBLE  AS latitude,
        NULL::DOUBLE  AS longitude,
        NULL::VARCHAR AS image_path,
        _source
    FROM silver.fixtures
    WHERE venue_id IS NOT NULL
      AND venue_id NOT IN (SELECT venue_id FROM from_venues)
      AND venue_name IS NOT NULL
),
-- Highlightly names its grounds but mints no venue id, so the ground's name
-- IS its identity there. One row per distinct name, latest match wins for the
-- attributes (a capacity can be revised).
from_highlightly AS (
    SELECT DISTINCT ON (venue_name)
        NULL::INTEGER  AS venue_id,
        venue_name     AS name,
        NULL           AS address,
        venue_city     AS city,
        NULL           AS country,
        NULL::VARCHAR  AS surface,
        venue_capacity AS capacity,
        NULL::DOUBLE   AS latitude,
        NULL::DOUBLE   AS longitude,
        NULL::VARCHAR  AS image_path,
        _source
    FROM silver.fixtures
    WHERE _source = 'highlightly'
      AND venue_name IS NOT NULL
    ORDER BY venue_name, starting_at DESC
),
combined AS (
    -- Drop duplicate venue ids so one physical ground gets one stadium_sk. The
    -- canonical id survives with its own (fuller) attributes; the facts map
    -- their venue_id through the same macro, so nothing is orphaned.
    SELECT * FROM from_venues
    WHERE venue_id = silver.canonical_venue_id(venue_id)
    UNION ALL
    SELECT * FROM from_fixtures
    WHERE venue_id = silver.canonical_venue_id(venue_id)
    UNION ALL
    SELECT * FROM from_highlightly
),
keyed AS (
    -- The durable key a merge can rely on: a provider id where one exists,
    -- the ground's name where the provider mints none. Never exposed - it
    -- exists so an entity keeps one surrogate key for life.
    SELECT *, COALESCE(venue_id::VARCHAR, name) AS stadium_key
    FROM combined
)
SELECT

    ROW_NUMBER() OVER (ORDER BY stadium_key, _source) AS stadium_sk,

    venue_id   AS stadium_id,
    name       AS stadium_name,
    address    AS stadium_address,
    city       AS stadium_city,
    country    AS stadium_country,
    capacity   AS stadium_capacity,
    surface    AS stadium_surface,
    latitude   AS stadium_latitude,
    longitude  AS stadium_longitude,
    image_path AS stadium_image,
    _source,
    stadium_key
FROM keyed;

CREATE TABLE IF NOT EXISTS gold.dim_stadium AS SELECT * FROM next_dim_stadium WHERE false;

MERGE INTO gold.dim_stadium AS t
USING (
    SELECT n.* REPLACE (n.stadium_sk + keys.max_key AS stadium_sk)
    FROM next_dim_stadium AS n
    CROSS JOIN (SELECT coalesce(max(stadium_sk), 0) AS max_key FROM gold.dim_stadium WHERE stadium_sk > 0) AS keys
) AS s
ON t.stadium_sk > 0 AND t.stadium_key IS NOT DISTINCT FROM s.stadium_key AND t._source IS NOT DISTINCT FROM s._source
WHEN MATCHED THEN UPDATE SET
    stadium_name = s.stadium_name,
    stadium_address = s.stadium_address,
    stadium_city = s.stadium_city,
    stadium_country = s.stadium_country,
    stadium_capacity = s.stadium_capacity,
    stadium_surface = s.stadium_surface,
    stadium_latitude = s.stadium_latitude,
    stadium_longitude = s.stadium_longitude,
    stadium_image = s.stadium_image
WHEN NOT MATCHED THEN INSERT BY NAME;

DELETE FROM gold.dim_stadium WHERE stadium_sk IN (-1, -2);
INSERT INTO gold.dim_stadium SELECT * FROM (VALUES (-1, NULL::INTEGER, 'Unknown Stadium', 'Unknown Stadium Address', 'Unknown Stadium City', 'Unknown Stadium Country', NULL::INTEGER, 'Unknown Stadium Surface', NULL::DOUBLE, NULL::DOUBLE, NULL::VARCHAR, NULL::VARCHAR, NULL::VARCHAR), (-2, NULL::INTEGER, 'Not Applicable Stadium', 'Not Applicable Stadium Address', 'Not Applicable Stadium City', 'Not Applicable Stadium Country', NULL::INTEGER, 'Not Applicable Stadium Surface', NULL::DOUBLE, NULL::DOUBLE, NULL::VARCHAR, NULL::VARCHAR, NULL::VARCHAR)) t(stadium_sk, stadium_id, stadium_name, stadium_address, stadium_city, stadium_country, stadium_capacity, stadium_surface, stadium_latitude, stadium_longitude, stadium_image, _source, stadium_key);
DROP TABLE next_dim_stadium;
COMMIT;
