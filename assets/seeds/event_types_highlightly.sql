/* @bruin
name: silver.event_types_highlightly
type: duckdb.sql
materialization:
  type: table
@bruin */

SELECT * FROM (VALUES
    ('Goal', 14::BIGINT, 'GOAL', 'Goal', NULL::VARCHAR, NULL::VARCHAR),
    ('Own Goal', 15::BIGINT, 'OWNGOAL', 'Own Goal', NULL::VARCHAR, NULL::VARCHAR),
    ('Penalty', 16::BIGINT, 'PENALTY', 'Penalty', NULL::VARCHAR, NULL::VARCHAR),
    ('Missed Penalty', 17::BIGINT, 'MISSED_PENALTY', 'Missed Penalty', NULL::VARCHAR, NULL::VARCHAR),
    ('Substitution', 18::BIGINT, 'SUBSTITUTION', 'Substitution', NULL::VARCHAR, NULL::VARCHAR),
    ('Yellow Card', 19::BIGINT, 'YELLOWCARD', 'Yellowcard', NULL::VARCHAR, NULL::VARCHAR),
    ('Red Card', 20::BIGINT, 'REDCARD', 'Redcard', NULL::VARCHAR, NULL::VARCHAR),
    ('VAR Goal Cancelled', 10::BIGINT, 'VAR', 'VAR', 'Goal Cancelled', NULL::VARCHAR),
    ('VAR Goal Cancelled - Offside', 10::BIGINT, 'VAR', 'VAR', 'Goal Cancelled', 'Offside'),
    ('VAR Penalty', 10::BIGINT, 'VAR', 'VAR', 'Penalty', NULL::VARCHAR),
    ('VAR Penalty Cancelled', 10::BIGINT, 'VAR', 'VAR', 'Penalty Cancelled', NULL::VARCHAR)
) AS seed(highlightly_type, type_id, type_developer_name, type_name, addition, info)
