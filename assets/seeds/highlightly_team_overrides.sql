/* @bruin
name: silver.highlightly_team_overrides
type: duckdb.sql
materialization:
  type: table
@bruin */

SELECT * FROM (VALUES
    (11917337::BIGINT, 1948723::BIGINT, 'León FC', 'Provider never resolved the opponent for the Apertura 2023 quarter-final first leg of 2023-11-30, publishing it as the placeholder ''TBC KO''. Identified from the tie''s second leg on 2023-12-03 (Club América vs León FC); the other three quarter-finals pair consistently, so León is the only possible opponent.')
) AS seed(placeholder_team_id, canonical_team_id, canonical_team_name, reason)
