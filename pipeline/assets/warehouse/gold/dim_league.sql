/* @bruin
name: gold.dim_league
type: duckdb.sql
depends:
- silver.core_countries
- silver.league
columns:
- name: league_sk
  checks:
  - name: not_null
  - name: unique
- name: league_id
custom_checks:
- name: league_id_not_null
  count: 0
  query: SELECT 1 FROM gold.dim_league WHERE (league_sk > 0) AND league_id IS NULL
- name: league_id_unique
  count: 0
  query: SELECT 1 FROM gold.dim_league WHERE (league_sk > 0) AND league_id IS NOT NULL GROUP BY league_id HAVING count(*)
    > 1
- name: assert_dimension_dummy_rows
  query: |-
    SELECT expected_sk FROM (VALUES (-1), (-2)) AS t(expected_sk)
    WHERE expected_sk NOT IN (SELECT league_sk FROM gold.dim_league)
  count: 0
@bruin */

-- Preserve surrogate keys already assigned to business keys.
BEGIN TRANSACTION;
CREATE SCHEMA IF NOT EXISTS gold;
CREATE TEMP TABLE next_dim_league AS
-- src exists so _source is a real column the surrogate-key ordering can use:
-- a window ORDER BY cannot reference a SELECT alias, and ordering by a bare
-- literal would silently stop being source-aware the moment a second feed
-- lands here.
WITH src AS (
    SELECT
        l.id              AS league_id,
        l.name            AS league_name,
        l.type            AS league_type,
        l.image_path      AS league_logo,
        c.name            AS league_country,
        c.iso2            AS league_country_code,
        c.flag_image_path AS league_country_flag,
        l.short_code      AS league_short_code,
        l.sub_type        AS league_sub_type,
        l.active          AS league_is_active,
        l._source
    FROM silver.league l
    LEFT JOIN silver.core_countries c ON c.id = l.country_id
    WHERE l.id IS NOT NULL
)
SELECT

    ROW_NUMBER() OVER (ORDER BY league_id, _source) AS league_sk,

    league_id,
    league_name,
    league_type,
    league_logo,
    league_country,
    league_country_code,
    league_country_flag,
    league_short_code,
    league_sub_type,
    league_is_active,
    _source
FROM src;

CREATE TABLE IF NOT EXISTS gold.dim_league AS SELECT * FROM next_dim_league WHERE false;

MERGE INTO gold.dim_league AS t
USING (
    SELECT n.* REPLACE (n.league_sk + keys.max_key AS league_sk)
    FROM next_dim_league AS n
    CROSS JOIN (SELECT coalesce(max(league_sk), 0) AS max_key FROM gold.dim_league WHERE league_sk > 0) AS keys
) AS s
ON t.league_sk > 0 AND t.league_id IS NOT DISTINCT FROM s.league_id AND t._source IS NOT DISTINCT FROM s._source
WHEN MATCHED THEN UPDATE SET
    league_name = s.league_name,
    league_type = s.league_type,
    league_logo = s.league_logo,
    league_country = s.league_country,
    league_country_code = s.league_country_code,
    league_country_flag = s.league_country_flag,
    league_short_code = s.league_short_code,
    league_sub_type = s.league_sub_type,
    league_is_active = s.league_is_active
WHEN NOT MATCHED THEN INSERT BY NAME;

DELETE FROM gold.dim_league WHERE league_sk IN (-1, -2);
INSERT INTO gold.dim_league SELECT * FROM (VALUES (-1, NULL::INTEGER, 'Unknown League', 'Unknown League Type', NULL::VARCHAR, 'Unknown League Country', 'UNK', NULL::VARCHAR, 'UNK', 'Unknown League Sub Type', NULL::BOOLEAN, NULL::VARCHAR), (-2, NULL::INTEGER, 'Not Applicable League', 'Not Applicable League Type', NULL::VARCHAR, 'Not Applicable League Country', 'N/A', NULL::VARCHAR, 'N/A', 'Not Applicable League Sub Type', NULL::BOOLEAN, NULL::VARCHAR)) t(league_sk, league_id, league_name, league_type, league_logo, league_country, league_country_code, league_country_flag, league_short_code, league_sub_type, league_is_active, _source);
DROP TABLE next_dim_league;
COMMIT;
