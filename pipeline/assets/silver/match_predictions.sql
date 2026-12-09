/* @bruin
name: silver.match_predictions
type: duckdb.sql
materialization:
  type: table
depends:
- bronze.datascience__match_predictions
@bruin */

-- Typed pass-through of the data science handover (see pipeline/helpers/datascience/README.md).
-- Silver preserves the contract shape (one row per fixture, home/away perspective);
-- the explosion to team-side grain happens in gold. The natural key is
-- (match_id, _source): match_id is a provider id, so it only identifies a
-- fixture alongside the provider that issued it.
SELECT
    match_id,
    league_id,
    season,
    round_number,
    match_name,
    kickoff_at,
    home_win_prob,
    draw_prob,
    away_win_prob,
    home_goals_exp,
    away_goals_exp,
    model_version,
    predicted_at,
    _source
FROM bronze.datascience__match_predictions
