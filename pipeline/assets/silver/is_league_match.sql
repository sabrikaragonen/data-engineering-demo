/* @bruin
name: silver.is_league_match
type: duckdb.sql
@bruin */

CREATE SCHEMA IF NOT EXISTS silver;

-- "Does this fixture belong to its own league's competition?"
-- The scope rule for every league fact — decides what exists in
-- fct_team_matches, fct_match_events, fct_player_appearances and dim_match.
--
-- Denmark (271) / Scotland (501), both Sportmonks: GROUP_STAGE covers
-- Regular Season, Championship Round and Relegation Round (Scotland's
-- post-split phase is modelled as groups inside a GROUP_STAGE stage, so it
-- is already in scope). The excluded KNOCK_OUT stages are the Europa and
-- Conference League play-offs — qualification for a DIFFERENT competition
-- that Superliga clubs happen to contest — plus the relegation play-off
-- final. Those are not league matches and never count toward league totals.
--
-- A new league adds its own branch. Liga MX will be the first where the
-- answer is not simply GROUP_STAGE: the liguilla is the Apertura/Clausura
-- title decider, so it IS a league match despite being knockout football.
--
-- Unlisted leagues fail closed — a league with no branch here produces no
-- gold rows at all, which is loud and immediate rather than subtly wrong.
CREATE OR REPLACE MACRO silver.is_league_match(league_id_col, stage_type_col) AS
(CASE
        WHEN league_id_col IN (271, 501) THEN stage_type_col = 'GROUP_STAGE'
        -- Highlightly leagues (La Liga, Süper Lig, Liga MX): the feed is
        -- queried per league id, so every fixture it returns belongs to that
        -- domestic competition. Liga MX's liguilla is included deliberately —
        -- it is the competition's own title decider, not a different cup.
        WHEN league_id_col IN (119924, 173537, 223746) THEN TRUE
        ELSE FALSE
    END);
