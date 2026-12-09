/* @bruin
name: silver.highlightly_round_overrides
type: duckdb.sql
materialization:
  type: table
@bruin */

SELECT * FROM (VALUES
    (1264585082::BIGINT, 'highlightly', 'Apertura - Reclasificación', 'Play-in match published as ''Semi-finals''. Played 2025-11-21, before the Apertura 2025 quarter-finals began on 2025-11-27, so it cannot be a semi-final. Apertura 2025 is the season whose labels also lost their tournament prefix.'),
    (1264584231::BIGINT, 'highlightly', 'Apertura - Reclasificación', 'Play-in match published as ''Semi-finals''. Played 2025-11-21, before the Apertura 2025 quarter-finals began on 2025-11-27.'),
    (1266202833::BIGINT, 'highlightly', 'Apertura - Play-offs', 'Play-in decider published as ''Final''. Played 2025-11-24, before the Apertura 2025 quarter-finals began on 2025-11-27; the actual final was Toluca vs Tigres on 12 and 15 December. Two matches then a decider matches the play-in format used in every other tournament since 2023/24.')
) AS seed(fixture_id, source, corrected_round_name, reason)
