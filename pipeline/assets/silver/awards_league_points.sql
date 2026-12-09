/* @bruin
name: silver.awards_league_points
type: duckdb.sql
depends:
  - silver.conformed_round_type
@bruin */

CREATE SCHEMA IF NOT EXISTS silver;

-- "Does this fixture put points on the league table?"
-- Drives both dim_match.match_type and fct_team_matches.points_earned, so
-- the two can never disagree about the same fixture.
--
-- Identical to is_league_match for Denmark and Scotland: everything in
-- scope also awards points. Liga MX will be the first divergence — the
-- liguilla is a league match, but the Apertura/Clausura table is the 17
-- regular rounds only, so a semifinal win adds nothing to it and those
-- fixtures must carry NULL points.
CREATE OR REPLACE MACRO silver.awards_league_points(league_id_col, stage_type_col, stage_name_col, group_name_col, round_name_col) AS
(CASE
        WHEN league_id_col IN (271, 501) THEN stage_type_col = 'GROUP_STAGE'
        -- Spain and Turkey are pure double round-robins: every fixture in the
        -- feed is a numbered league round and every one awards points.
        WHEN league_id_col IN (119924, 173537) THEN TRUE
        -- Liga MX diverges. The Apertura/Clausura table is the numbered rounds
        -- only; the liguilla decides the title but adds nothing to the table,
        -- so those fixtures carry NULL points.
        --
        -- Decided on the CONFORMED round, not the provider's spelling, so
        -- this rule and dim_match.match_round_type can never disagree about
        -- the same fixture. Fails closed: a round we cannot classify is not a
        -- regular round, which is the safe direction - a missed knockout costs
        -- a match its points, a missed regular round would corrupt the table.
        WHEN league_id_col = 223746
            THEN silver.conformed_round_type(league_id_col, stage_name_col, group_name_col, round_name_col) = 'Regular Season'
        ELSE FALSE
    END);
