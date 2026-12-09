/* @bruin
name: silver.fixture_score_corrections
type: duckdb.sql
materialization:
  type: table
@bruin */

SELECT * FROM (VALUES
    (218893::BIGINT, 1703::BIGINT, 1::BIGINT),
    (218893::BIGINT, 2905::BIGINT, 4::BIGINT),
    (220284::BIGINT, 1371::BIGINT, 2::BIGINT),
    (220284::BIGINT, 2356::BIGINT, 4::BIGINT),
    (220770::BIGINT, 2447::BIGINT, 3::BIGINT),
    (220770::BIGINT, 2905::BIGINT, 0::BIGINT),
    (19146719::BIGINT, 246::BIGINT, 0::BIGINT),
    (19146719::BIGINT, 273::BIGINT, 1::BIGINT)
) AS seed(fixture_id, team_id, goals_scored_corrected)
