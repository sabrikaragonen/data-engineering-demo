/* @bruin
name: silver.referee_id_overrides
type: duckdb.sql
materialization:
  type: table
@bruin */

SELECT * FROM (VALUES
    (1026::BIGINT, 18335::BIGINT),
    (1034::BIGINT, 18335::BIGINT)
) AS seed(referee_id, canonical_referee_id)
