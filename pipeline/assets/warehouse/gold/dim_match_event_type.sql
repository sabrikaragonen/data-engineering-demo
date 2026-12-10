/* @bruin
name: gold.dim_match_event_type
type: duckdb.sql
depends:
- silver.fixture_events
- silver.types
columns:
- name: match_event_type_sk
  checks:
  - name: not_null
  - name: unique
- name: event_group
  checks:
  - name: not_null
- name: event_type_name
  checks:
  - name: not_null
- name: event_sub_type_name
  checks:
  - name: not_null
custom_checks:
- name: event_group_accepted_values
  count: 0
  query: SELECT 1 FROM gold.dim_match_event_type WHERE event_group NOT IN ('Goal', 'Missed Penalty', 'Card', 'Substitution',
    'VAR', 'Corner', 'Penalty Shootout', 'Unknown Event Group', 'Not Applicable Event Group')
- name: unique_grain
  count: 0
  query: SELECT 1 FROM gold.dim_match_event_type GROUP BY event_type_code, event_sub_type_code HAVING count(*) > 1
- name: assert_dimension_dummy_rows
  query: |-
    SELECT expected_sk FROM (VALUES (-1), (-2)) AS t(expected_sk)
    WHERE expected_sk NOT IN (SELECT match_event_type_sk FROM gold.dim_match_event_type)
  count: 0
@bruin */

-- Preserve surrogate keys already assigned to business keys.
BEGIN TRANSACTION;
CREATE SCHEMA IF NOT EXISTS gold;
CREATE TEMP TABLE next_dim_match_event_type AS
-- Match event taxonomy at (type, sub-type) grain, derived from the observed
-- event stream. event_group classifies the moment by its effect on the match
-- (an own goal IS a goal: the scoreboard moves), not by the provider's
-- taxonomy. Merge on the code pair keeps SKs stable forever: a new provider
-- combo is auto-inserted with the next SK and the provider's display name,
-- and a brand-new type lands in 'Unclassified Event Group' — which fails the
-- event_group accepted_values test, forcing a deliberate classification here
-- rather than a silent guess.
WITH observed AS (
    SELECT
        e.type_developer_name                      AS event_type_code,
        COALESCE(st.developer_name, 'UNSPECIFIED') AS event_sub_type_code,
        MAX(e.type_name)                           AS source_type_name,
        MAX(st.name)                               AS source_sub_type_name
    FROM silver.fixture_events e
    LEFT JOIN silver.types st ON st.id = e.sub_type_id
    WHERE e.type_developer_name IS NOT NULL
    GROUP BY 1, 2
)
SELECT

    ROW_NUMBER() OVER (ORDER BY event_type_code, event_sub_type_code) AS match_event_type_sk,

    CASE
        WHEN event_type_code IN ('GOAL', 'OWNGOAL', 'PENALTY')             THEN 'Goal'
        WHEN event_type_code = 'MISSED_PENALTY'                            THEN 'Missed Penalty'
        WHEN event_type_code IN ('YELLOWCARD', 'YELLOWREDCARD', 'REDCARD') THEN 'Card'
        WHEN event_type_code = 'SUBSTITUTION'                              THEN 'Substitution'
        WHEN event_type_code IN ('VAR', 'VAR_CARD')                        THEN 'VAR'
        WHEN event_type_code = 'CORNER'                                    THEN 'Corner'
        WHEN event_type_code IN ('PENALTY_SHOOTOUT_GOAL', 'PENALTY_SHOOTOUT_MISS') THEN 'Penalty Shootout'
        ELSE 'Unclassified Event Group'
    END AS event_group,
    CASE event_type_code
        WHEN 'YELLOWCARD'    THEN 'Yellow Card'
        WHEN 'YELLOWREDCARD' THEN 'Second Yellow Card'
        WHEN 'REDCARD'       THEN 'Red Card'
        WHEN 'VAR'           THEN 'VAR Review'
        WHEN 'VAR_CARD'      THEN 'VAR Card Review'
        ELSE COALESCE(source_type_name, event_type_code)
    END AS event_type_name,
    CASE
        WHEN event_sub_type_code = 'UNSPECIFIED' THEN 'Unspecified'
        ELSE COALESCE(source_sub_type_name, event_sub_type_code)
    END AS event_sub_type_name,
    event_type_code,
    event_sub_type_code
FROM observed;

CREATE TABLE IF NOT EXISTS gold.dim_match_event_type AS SELECT * FROM next_dim_match_event_type WHERE false;

MERGE INTO gold.dim_match_event_type AS t
USING (
    SELECT n.* REPLACE (n.match_event_type_sk + keys.max_key AS match_event_type_sk)
    FROM next_dim_match_event_type AS n
    CROSS JOIN (SELECT coalesce(max(match_event_type_sk), 0) AS max_key FROM gold.dim_match_event_type WHERE match_event_type_sk > 0) AS keys
) AS s
ON t.match_event_type_sk > 0 AND t.event_type_code IS NOT DISTINCT FROM s.event_type_code AND t.event_sub_type_code IS NOT DISTINCT FROM s.event_sub_type_code
WHEN MATCHED THEN UPDATE SET
    event_group = s.event_group,
    event_type_name = s.event_type_name,
    event_sub_type_name = s.event_sub_type_name
WHEN NOT MATCHED THEN INSERT BY NAME;

DELETE FROM gold.dim_match_event_type WHERE match_event_type_sk IN (-1, -2);
INSERT INTO gold.dim_match_event_type SELECT * FROM (VALUES (-1, 'Unknown Event Group', 'Unknown Event Type', 'Unknown Event Sub Type', 'UNKNOWN', 'UNKNOWN'), (-2, 'Not Applicable Event Group', 'Not Applicable Event Type', 'Not Applicable Event Sub Type', 'NOT_APPLICABLE', 'NOT_APPLICABLE')) t(match_event_type_sk, event_group, event_type_name, event_sub_type_name, event_type_code, event_sub_type_code);
DROP TABLE next_dim_match_event_type;
COMMIT;
