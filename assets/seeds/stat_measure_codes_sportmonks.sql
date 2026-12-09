/* @bruin
name: silver.stat_measure_codes_sportmonks
type: duckdb.sql
materialization:
  type: table
@bruin */

SELECT * FROM (VALUES
    (34::BIGINT, 'corners'),
    (45::BIGINT, 'possession_pct'),
    (52::BIGINT, 'goals'),
    (79::BIGINT, 'assists'),
    (83::BIGINT, 'red_cards'),
    (84::BIGINT, 'yellow_cards'),
    (85::BIGINT, 'yellow_red_cards'),
    (1605::BIGINT, 'dribbles_successful_pct')
) AS seed(type_id, measure_code)
