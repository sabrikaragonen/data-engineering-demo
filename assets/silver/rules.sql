/* @bruin
name: silver.rules
type: duckdb.sql
@bruin */

CREATE SCHEMA IF NOT EXISTS silver;

-- Maps a known duplicate venue id onto the id we keep. Deliberately a hand
-- curated list rather than a coordinate or name heuristic: real grounds do
-- sit within a few hundred metres of each other (shared complexes, rebuilt
-- stadiums next to their predecessor), so an automatic rule would merge
-- venues that are genuinely distinct.
--
-- 17691 "Brøndby IF's anlæg" -> 5659 "Brøndby Stadion". Same 29,000
-- capacity, 160 m apart, both grass; only Brøndby ever played home at
-- either, and the two labels alternate mid-season (Stadion in Feb and
-- March 2022, anlæg on 3 April, Stadion again on 14 April), which no real
-- ground move does. 17691 is the thinner record — null address, null
-- country, city repeating its own name — and 5659 is the id carrying
-- current fixtures.
--
-- The canonical id on the right must exist in silver venues; it is the row
-- whose attributes the dimension keeps.
CREATE OR REPLACE MACRO silver.canonical_venue_id(venue_id_col) AS
(CASE venue_id_col
        WHEN 17691 THEN 5659
        ELSE venue_id_col
    END);

-- One round vocabulary across every league, so a provider's spelling can
-- never reach a page or a filter.
--
-- The source is not the authority on how a round is named. Highlightly
-- alone reports the same Liga MX rounds as "Final" and "Finals",
-- "Reclasificación" and "Reclasificacion", and with or without the
-- tournament prefix ("Apertura - Semi-finals" in one season, bare
-- "Semi-finals" the next). Conform once here and every consumer -
-- points, display, filtering - agrees by construction.
--
-- Order matters: "Quarter-finals" and "Semi-finals" both contain
-- "final", so they must be tested first.
--
-- An unrecognised label resolves to 'Unclassified Round', which awards no
-- points and is surfaced by a test rather than guessed at.
CREATE OR REPLACE MACRO silver.conformed_round_type(league_id_col, stage_name_col, group_name_col, round_name_col) AS
(CASE
        -- Denmark / Scotland: the phase is carried by the stage and group.
        WHEN league_id_col = 501 AND group_name_col = 'Championship Group' THEN 'Championship Round'
        WHEN league_id_col = 501 AND group_name_col = 'Relegation Group'   THEN 'Relegation Round'
        WHEN league_id_col = 501 AND stage_name_col = '1st Phase'          THEN 'Regular Season'
        WHEN league_id_col IN (271, 501)                                         THEN stage_name_col

        -- Highlightly: the phase is carried by the round label alone.
        -- A trailing " - <number>" is a numbered league round in every one of
        -- these competitions.
        WHEN league_id_col IN (119924, 173537, 223746)
             AND regexp_matches(round_name_col, ' - [0-9]+$')                    THEN 'Regular Season'
        WHEN league_id_col = 223746 AND round_name_col ILIKE '%Reclasificaci%' THEN 'Reclasificación'
        WHEN league_id_col = 223746 AND round_name_col ILIKE '%Play-off%'      THEN 'Play-offs'
        WHEN league_id_col = 223746 AND round_name_col ILIKE '%Quarter-final%' THEN 'Quarter-finals'
        WHEN league_id_col = 223746 AND round_name_col ILIKE '%Semi-final%'    THEN 'Semi-finals'
        WHEN league_id_col = 223746 AND round_name_col ILIKE '%Final%'         THEN 'Final'

        ELSE 'Unclassified Round'
    END);

-- "Does this fixture have a final result?"
--
-- Every fact gates its measures on this, so it has to be answered per
-- source. Sportmonks publishes a coded state; Highlightly publishes only
-- free text and no coded state at all, which is the trap: a
-- state_developer_name test silently evaluates NOT FINISHED for every
-- Highlightly row rather than erroring, filling the fact with matches
-- marked unplayed - all measures NULL, no result, no points - that look
-- entirely plausible.
--
-- Highlightly's rule is deliberately NOT "has a score". An in-progress
-- match carries a current score (a "Half time" fixture is live, not
-- finished), so keying on score presence would put a half-time scoreline
-- on the league table.
--
-- The Cancelled clause is the awarded-result case: a walkover recorded as
-- Cancelled but carrying a real score put points on the table and belongs
-- in the fact. A cancelled fixture that was never played carries no score
-- and stays out.
--
-- Unlisted sources fail closed - a new provider produces no finished
-- matches at all, which is loud, rather than a fact full of blanks.
CREATE OR REPLACE MACRO silver.is_match_finished(source_col, state_developer_name_col, state_name_col, has_result_col) AS
(CASE
        WHEN source_col = 'sportmonks'
            THEN state_developer_name_col IN ('FT', 'FT_PEN', 'AET')
        WHEN source_col = 'highlightly'
            THEN state_name_col LIKE 'Finished%'
              OR (state_name_col = 'Cancelled' AND has_result_col)
        ELSE FALSE
    END);

-- The league's own local timezone, used for kick-off time and for the
-- hour that resolves dim_time.
--
-- There is no safe default. This macro previously fell back to
-- Europe/Copenhagen for any unlisted league, which was silently wrong the
-- moment a non-CET league arrived: Liga MX kick-offs read 05:00 for
-- matches that kicked off at 21:00, and Süper Lig ran an hour or two out.
-- Nothing failed - the times were simply wrong, and plausible enough to
-- go unnoticed.
--
-- An unlisted league now yields NULL, which propagates to a NULL kick-off
-- and an Unknown time_sk. A missing time is obvious; a wrong one is not.
--
-- Caveat for Liga MX: Mexico spans several zones and this is the zone
-- for the great majority of the league. Club Tijuana plays on Pacific
-- time, so its home kick-offs are an hour or two out. Fixing that
-- properly needs a stadium-level timezone, not a league-level one.
CREATE OR REPLACE MACRO silver.league_local_tz(league_id_col) AS
(CASE
        WHEN league_id_col = 271    THEN 'Europe/Copenhagen'    -- Danish Superliga
        WHEN league_id_col = 501    THEN 'Europe/London'        -- Scottish Premiership
        WHEN league_id_col = 119924 THEN 'Europe/Madrid'        -- La Liga
        WHEN league_id_col = 173537 THEN 'Europe/Istanbul'      -- Süper Lig (UTC+3, no DST)
        WHEN league_id_col = 223746 THEN 'America/Mexico_City'  -- Liga MX
        ELSE NULL
    END);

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
