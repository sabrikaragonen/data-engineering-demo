/* @bruin
name: gold.fct_team_matches
type: duckdb.sql
materialization:
  type: table
depends:
- gold.dim_coach
- gold.dim_date
- gold.dim_formation
- gold.dim_league
- gold.dim_match
- gold.dim_opponent_team
- gold.dim_referee
- gold.dim_stadium
- gold.dim_team
- gold.dim_time
- silver.fixture_coaches
- silver.fixture_events
- silver.fixture_formations
- silver.fixture_participants
- silver.fixture_referees
- silver.fixture_score_corrections
- silver.fixture_scores
- silver.fixture_statistics
- silver.fixtures
- silver.referee_name_aliases
- silver.awards_league_points
- silver.canonical_venue_id
- silver.is_league_match
- silver.is_match_finished
- silver.league_local_tz
- silver.stages
description: 'One row per (match, team side): both clubs in every league match, so a match contributes two rows. Every measure
  below is labelled with its ADDITIVITY, because the fact now carries 44 of them and most are counts that look interchangeable
  but are not.

  NULL never means zero. A measure is NULL when the source did not record it - permanently for Denmark and Scotland on the
  Highlightly-only measures, and before the deep-stat era for the new leagues themselves. AVG and SUM ignore NULLs, which
  is correct; COUNT(*) as a denominator is not - use COUNT(<measure>) so eras without the measure do not dilute it.'
columns:
- name: match_sk
  checks:
  - name: not_null
- name: team_sk
  checks:
  - name: not_null
- name: opponent_team_sk
  checks:
  - name: not_null
- name: team_side_sk
  checks:
  - name: not_null
- name: match_result_sk
  checks:
  - name: not_null
- name: goals_scored
  description: ADDITIVE. Goals scored by this team, including awarded walkover results.
- name: goals_conceded
  description: ADDITIVE.
- name: league_sk
  checks:
  - name: not_null
- name: points_earned
  description: ADDITIVE, but NULL-bearing by design. NULL where the fixture puts nothing on the table - an unfinished match,
    or a Liga MX liguilla tie. Summing gives points won on the pitch; it deliberately excludes administrative deductions,
    so it can differ from an official table.
- name: goals_ht_scored
  description: 'ADDITIVE. Goals scored by the interval. Read from the provider''s own 1ST_HALF score line where there is one,
    and counted off the event stream (minute <= 45) where there is not - only Sportmonks publishes the score line, and reading
    it alone put a fabricated 0 on every Highlightly row until #482.

    NULL, per the contract above, for a fixture whose provider published neither a half-time score nor a timeline: 29 Süper
    Lig matches and 2 Sportmonks fixtures. 0 means 0-0 at the break and nothing else.'
- name: goals_ht_conceded
  description: ADDITIVE. As goals_ht_scored, from the opponent's side.
- name: goals_scored_extra_time
  description: 'ADDITIVE, and an "OF WHICH" measure: these goals are already counted inside goals_scored, so the two must
    never be added together. Counted from the event stream (minutes 91-120), because only Sportmonks publishes an extra-time
    score line and only for three fixtures - the match clock is the one signal both feeds carry.'
- name: goals_conceded_extra_time
  description: ADDITIVE. Of which, as goals_scored_extra_time.
- name: goals_scored_penalty_shootout
  description: 'ADDITIVE, and NOT part of the score: a shootout decides who progresses, not the result, so these are excluded
    from goals_scored and the match is recorded as it finished - a Draw when a single-leg tie went to penalties. NULL when
    there was no shootout.

    Named for the shootout explicitly because a penalty converted in open play is an ordinary goal and is already inside goals_scored.'
- name: goals_conceded_penalty_shootout
  description: ADDITIVE. As goals_scored_penalty_shootout, from the other side.
- name: corner_kicks
  description: ADDITIVE.
- name: ball_possession_pct
  description: 'NON-ADDITIVE. A percentage: AVERAGE it, never SUM it. Summing possession across matches is meaningless and
    will silently produce numbers in the thousands.'
- name: yellow_cards
  description: ADDITIVE.
- name: red_cards
  description: ADDITIVE.
- name: expected_goals
  description: 'ADDITIVE - xG sums across matches, which is the point of it. Highlightly leagues only, and effectively 2025
    onwards: 2024 coverage is 6-17% of played matches, so a 2024 xG chart reads as near-empty rather than wrong.'
- name: expected_assists
  description: ADDITIVE. Same coverage caveat as expected_goals.
- name: shots_on_target
  description: ADDITIVE. Highlightly leagues only - NULL for Denmark and Scotland permanently, and NULL before the deep-stat
    era.
- name: shots_off_target
  description: ADDITIVE. Highlightly leagues only - NULL for Denmark and Scotland permanently, and NULL before the deep-stat
    era.
- name: shots_blocked
  description: ADDITIVE. Highlightly leagues only - NULL for Denmark and Scotland permanently, and NULL before the deep-stat
    era.
- name: shots_inside_box
  description: ADDITIVE. Highlightly leagues only - NULL for Denmark and Scotland permanently, and NULL before the deep-stat
    era.
- name: shots_outside_box
  description: ADDITIVE. Highlightly leagues only - NULL for Denmark and Scotland permanently, and NULL before the deep-stat
    era.
- name: big_chances_created
  description: ADDITIVE. Highlightly leagues only - NULL for Denmark and Scotland permanently, and NULL before the deep-stat
    era.
- name: key_passes
  description: ADDITIVE. Highlightly leagues only - NULL for Denmark and Scotland permanently, and NULL before the deep-stat
    era.
- name: passes_total
  description: ADDITIVE. Highlightly leagues only - NULL for Denmark and Scotland permanently, and NULL before the deep-stat
    era.
- name: passes_successful
  description: ADDITIVE. Highlightly leagues only - NULL for Denmark and Scotland permanently, and NULL before the deep-stat
    era.
- name: passes_failed
  description: ADDITIVE. Highlightly leagues only - NULL for Denmark and Scotland permanently, and NULL before the deep-stat
    era.
- name: passes_final_third
  description: ADDITIVE. Highlightly leagues only - NULL for Denmark and Scotland permanently, and NULL before the deep-stat
    era.
- name: passes_opposition_half
  description: ADDITIVE. Highlightly leagues only - NULL for Denmark and Scotland permanently, and NULL before the deep-stat
    era.
- name: passes_own_half
  description: ADDITIVE. Highlightly leagues only - NULL for Denmark and Scotland permanently, and NULL before the deep-stat
    era.
- name: passes_backward
  description: ADDITIVE. Highlightly leagues only - NULL for Denmark and Scotland permanently, and NULL before the deep-stat
    era.
- name: long_passes
  description: ADDITIVE. Highlightly leagues only - NULL for Denmark and Scotland permanently, and NULL before the deep-stat
    era.
- name: long_passes_successful
  description: ADDITIVE. Highlightly leagues only - NULL for Denmark and Scotland permanently, and NULL before the deep-stat
    era.
- name: crosses
  description: ADDITIVE. Highlightly leagues only - NULL for Denmark and Scotland permanently, and NULL before the deep-stat
    era.
- name: crosses_successful
  description: ADDITIVE. Highlightly leagues only - NULL for Denmark and Scotland permanently, and NULL before the deep-stat
    era.
- name: dribbles
  description: ADDITIVE. Highlightly leagues only - NULL for Denmark and Scotland permanently, and NULL before the deep-stat
    era.
- name: dribbles_successful
  description: ADDITIVE. Highlightly leagues only - NULL for Denmark and Scotland permanently, and NULL before the deep-stat
    era.
- name: tackles
  description: ADDITIVE. Highlightly leagues only - NULL for Denmark and Scotland permanently, and NULL before the deep-stat
    era.
- name: tackles_successful
  description: ADDITIVE. Highlightly leagues only - NULL for Denmark and Scotland permanently, and NULL before the deep-stat
    era.
- name: interceptions
  description: ADDITIVE. Highlightly leagues only - NULL for Denmark and Scotland permanently, and NULL before the deep-stat
    era.
- name: clearances
  description: ADDITIVE. Highlightly leagues only - NULL for Denmark and Scotland permanently, and NULL before the deep-stat
    era.
- name: aerial_duels
  description: ADDITIVE. Highlightly leagues only - NULL for Denmark and Scotland permanently, and NULL before the deep-stat
    era.
- name: aerial_duels_successful
  description: ADDITIVE. Highlightly leagues only - NULL for Denmark and Scotland permanently, and NULL before the deep-stat
    era.
- name: goalkeeper_saves
  description: ADDITIVE. Highlightly leagues only - NULL for Denmark and Scotland permanently, and NULL before the deep-stat
    era.
- name: fouls
  description: ADDITIVE. Highlightly leagues only - NULL for Denmark and Scotland permanently, and NULL before the deep-stat
    era.
- name: offsides
  description: ADDITIVE. Highlightly leagues only - NULL for Denmark and Scotland permanently, and NULL before the deep-stat
    era.
- name: attacks
  description: ADDITIVE. Highlightly leagues only - NULL for Denmark and Scotland permanently, and NULL before the deep-stat
    era.
- name: free_kicks
  description: ADDITIVE. Highlightly leagues only - NULL for Denmark and Scotland permanently, and NULL before the deep-stat
    era.
- name: goal_kicks
  description: ADDITIVE. Highlightly leagues only - NULL for Denmark and Scotland permanently, and NULL before the deep-stat
    era.
- name: throw_ins
  description: ADDITIVE. Highlightly leagues only - NULL for Denmark and Scotland permanently, and NULL before the deep-stat
    era.
custom_checks:
- name: team_side_sk_accepted_values
  count: 0
  query: SELECT 1 FROM gold.fct_team_matches WHERE team_side_sk NOT IN (1, 2, -1, -2)
- name: match_result_sk_accepted_values
  count: 0
  query: SELECT 1 FROM gold.fct_team_matches WHERE match_result_sk NOT IN (1, 2, 3, 4, -1, -2)
- name: goals_scored_not_null
  count: 0
  query: SELECT 1 FROM gold.fct_team_matches WHERE (match_result_sk IN (1, 2, 3)) AND goals_scored IS NULL
- name: goals_conceded_not_null
  count: 0
  query: SELECT 1 FROM gold.fct_team_matches WHERE (match_result_sk IN (1, 2, 3)) AND goals_conceded IS NULL
- name: unique_grain
  count: 0
  query: SELECT 1 FROM gold.fct_team_matches GROUP BY match_sk, team_side_sk HAVING count(*) > 1
- name: assert_completed_matches_have_fact_rows
  query: |-
    -- Completed fixtures still present in silver must have fact rows.
    -- dim_match retains surrogate keys even after a provider removes a fixture.
    SELECT dm.match_sk, dm.match_name
    FROM gold.dim_match dm
    WHERE dm.match_sk > 0
      AND dm.match_status IN ('Full Time', 'After Extra Time', 'After Penalties',
                              'Finished', 'Finished after extra time', 'Finished after penalties')
      AND EXISTS (
          SELECT 1 FROM silver.fixtures f WHERE f.id = dm.match_id AND f._source = dm._source
      )
      AND dm.match_sk NOT IN (SELECT DISTINCT match_sk FROM gold.fct_team_matches WHERE match_sk > 0)
  count: 0
- name: assert_fct_team_matches_fk_integrity
  query: |-
    -- For completed matches (result is Win/Draw/Loss), core dimension FKs must resolve
    -- to real rows (not Unknown/-1). team_sk, opponent_team_sk, match_sk, and
    -- stadium_sk falling back to -1 indicates a broken join that would corrupt reporting.
    SELECT 'team_sk'          AS fk, match_sk FROM gold.fct_team_matches
    WHERE match_result_sk IN (1, 2, 3) AND team_sk = -1
    UNION ALL
    SELECT 'opponent_team_sk', match_sk FROM gold.fct_team_matches
    WHERE match_result_sk IN (1, 2, 3) AND opponent_team_sk = -1
    UNION ALL
    SELECT 'match_sk',         match_sk FROM gold.fct_team_matches
    WHERE match_result_sk IN (1, 2, 3) AND match_sk = -1
    UNION ALL
    -- stadium_sk resolving to Unknown is only a defect when the source actually
    -- recorded a venue. Highlightly publishes a ground for roughly a third of its
    -- fixtures, so asserting a stadium on every finished match would be asserting
    -- one provider's data completeness, not referential integrity. This checks the
    -- join instead: a venue was named, yet no dimension member was found.
    SELECT 'stadium_sk',       f.match_sk
    FROM gold.fct_team_matches f
    JOIN gold.dim_match dm ON dm.match_sk = f.match_sk
    JOIN silver.fixtures fx ON fx.id = dm.match_id AND fx._source = dm._source
    WHERE f.match_result_sk IN (1, 2, 3)
      AND f.stadium_sk = -1
      AND fx.venue_name IS NOT NULL
  count: 0
- name: assert_fct_two_rows_per_match
  query: |-
    -- Every completed match must have exactly 2 rows in fct_team_matches: home + away.
    -- Violations indicate a broken incremental merge or missing participant data.
    SELECT match_sk, count(*) AS row_count
    FROM gold.fct_team_matches
    WHERE match_sk > 0
    GROUP BY match_sk
    HAVING count(*) != 2
  count: 0
- name: assert_ht_goals_leq_ft_goals
  query: |-
    -- Halftime goals scored/conceded can never exceed fulltime totals.
    -- Warn only: 3 Sportmonks fixtures have known corrupted score data (same as silver halftime test).

    SELECT match_sk, team_sk, goals_ht_scored, goals_scored, goals_ht_conceded, goals_conceded
    FROM gold.fct_team_matches
    WHERE match_result_sk IN (1, 2, 3)
      AND (
          (goals_ht_scored   IS NOT NULL AND goals_ht_scored   > goals_scored)
       OR (goals_ht_conceded IS NOT NULL AND goals_ht_conceded > goals_conceded)
      )
  count: 0
  blocking: false
- name: assert_liga_mx_knockout_shape
  query: |-
    -- Liga MX's liguilla has a fixed shape: four quarter-final ties, two
    -- semi-final ties and one final, each played over two legs - 8, 4 and 2
    -- matches. Any tournament that has reached the knockout stage must show
    -- exactly that.
    --
    -- This is a structural check on the round conformance, not on the source. The
    -- provider has already mislabelled a tournament's play-in matches as
    -- "Semi-finals" and "Final" (Apertura 2025, corrected by seed); had this test
    -- existed then, it would have caught it as 6 semi-finals and 3 finals.
    --
    -- The play-in is deliberately NOT asserted: its size changes with the format
    -- (four repechaje matches through 2022/23, three play-in matches since), and
    -- one tournament is missing it at source entirely.
    WITH knockout_shape AS (
        SELECT
            d.season_mexico                     AS tournament,
            dm.match_round_type,
            COUNT(DISTINCT f.match_sk)          AS matches
        FROM gold.fct_team_matches f
        JOIN gold.dim_match  dm ON dm.match_sk  = f.match_sk
        JOIN gold.dim_date   d  ON d.date_sk    = f.date_sk
        JOIN gold.dim_league dl ON dl.league_sk = f.league_sk
        WHERE dl.league_id = 223746
          AND dm.match_round_type IN ('Quarter-finals', 'Semi-finals', 'Final')
          AND d.season_mexico IS NOT NULL
        GROUP BY 1, 2
    )
    SELECT tournament, match_round_type, matches
    FROM knockout_shape
    WHERE matches != CASE match_round_type
                         WHEN 'Quarter-finals' THEN 8
                         WHEN 'Semi-finals'    THEN 4
                         WHEN 'Final'          THEN 2
                     END
  count: 0
- name: assert_no_negative_match_stats
  query: |-
    -- All match-level counting stats must be non-negative.
    SELECT 'goals_scored'    AS col, match_sk, team_sk FROM gold.fct_team_matches WHERE goals_scored    < 0
    UNION ALL
    SELECT 'goals_conceded',           match_sk, team_sk FROM gold.fct_team_matches WHERE goals_conceded  < 0
    UNION ALL
    SELECT 'goals_ht_scored',          match_sk, team_sk FROM gold.fct_team_matches WHERE goals_ht_scored < 0
    UNION ALL
    SELECT 'goals_ht_conceded',        match_sk, team_sk FROM gold.fct_team_matches WHERE goals_ht_conceded < 0
    UNION ALL
    SELECT 'corner_kicks',             match_sk, team_sk FROM gold.fct_team_matches WHERE corner_kicks    < 0
    UNION ALL
    SELECT 'yellow_cards',             match_sk, team_sk FROM gold.fct_team_matches WHERE yellow_cards    < 0
    UNION ALL
    SELECT 'red_cards',                match_sk, team_sk FROM gold.fct_team_matches WHERE red_cards       < 0
    UNION ALL
    SELECT 'ball_possession_pct',      match_sk, team_sk FROM gold.fct_team_matches WHERE ball_possession_pct < 0
  count: 0
- name: assert_no_uniformly_zero_measures
  query: |-
    -- No measure may be zero on every recorded row of an entire league.
    --
    -- This is the check that would have caught #482. Half-time goals were 0 on all
    -- 13,018 rows of the three Highlightly leagues, because the provider publishes
    -- no half-time score and the missing value was COALESCEd to zero. Nothing else
    -- could catch it: 0 is a legal half-time score, so the column looked recorded,
    -- looked plausible, and answered "level at the break" for 100% of matches.
    --
    -- The general shape of that trap is a measure the feed omits whose zero is
    -- believable, so the assertion is made over every measure at once rather than
    -- the two that happened to fail. A league that genuinely never records a
    -- measure leaves it NULL and is not counted here - that is the contract.
    --
    -- The extra-time pair is excluded: a league whose format has no knockout round
    -- plays no extra time, so all-zero is the true answer for Denmark, Scotland,
    -- La Liga and the Süper Lig. Liga MX has a liguilla and does report them.
    --
    -- The 100-row floor keeps a league in its first weeks from failing on a measure
    -- that simply has not happened yet.
    WITH measures AS (
        UNPIVOT (
            SELECT * EXCLUDE (
                date_sk, time_sk, team_sk, opponent_team_sk, stadium_sk, referee_sk,
                match_sk, coach_sk, formation_sk, team_side_sk, match_result_sk,
                goals_scored_extra_time, goals_conceded_extra_time
            )
            FROM gold.fct_team_matches
            WHERE match_result_sk IN (1, 2, 3)
        )
        ON COLUMNS (* EXCLUDE (league_sk))
        INTO NAME measure VALUE value
    )
    SELECT
        league_sk,
        measure,
        COUNT(value) AS recorded_rows
    FROM measures
    GROUP BY league_sk, measure
    HAVING COUNT(value) > 100
       AND MAX(value) = 0
  count: 0
- name: assert_points_earned_consistency
  query: |-
    -- Win → 3 pts, Draw → 1 pt, Loss → 0 pts. Any violation means corrupted fact data.
    SELECT match_sk, team_side_sk, goals_scored, goals_conceded, points_earned
    FROM gold.fct_team_matches
    WHERE points_earned IS NOT NULL
      AND NOT (
          (goals_scored > goals_conceded AND points_earned = 3) OR
          (goals_scored = goals_conceded AND points_earned = 1) OR
          (goals_scored < goals_conceded AND points_earned = 0)
      )
  count: 0
- name: assert_possession_sums_to_100
  query: |-
    -- Home + away possession must sum to 100% per match (within 1pp rounding tolerance).
    -- Only checked when both teams report possession (i.e. count = 2 non-NULL rows).
    SELECT match_sk, sum(ball_possession_pct) AS total_possession
    FROM gold.fct_team_matches
    WHERE ball_possession_pct IS NOT NULL
      AND match_sk > 0
    GROUP BY match_sk
    HAVING count(*) = 2
       AND abs(sum(ball_possession_pct) - 100) > 1
  count: 0
- name: assert_min_row_count
  query: |-
    SELECT COUNT(*) AS actual, 2000 AS min_expected
    FROM gold.fct_team_matches
    WHERE match_sk > 0
    HAVING COUNT(*) < 2000
  count: 0
@bruin */

WITH fixtures_with_result AS (
    -- Whether the provider recorded a scoreline at all; only the awarded-result
    -- branch of is_match_finished consults it.
    SELECT DISTINCT fixture_id, _source
    FROM silver.fixture_scores
    WHERE description = 'CURRENT'
),
all_fixtures AS (
    SELECT
        f.id       AS fixture_id,
        f.league_id,
        f.venue_id,
        f.venue_name,
        f.starting_at,
        f._source,
        sg.type_developer_name AS stage_type,
        sg.name                AS stage_name,
        f.group_name,
        f.round_name,
        silver.is_match_finished(f._source, f.state_developer_name, f.state_name,
                             fr.fixture_id IS NOT NULL) AS is_finished
    FROM silver.fixtures f
    -- LEFT, not INNER: Highlightly has no stage entity, so an inner join would
    -- drop its fixtures before the scope macro below ever got to judge them.
    -- Scope is the macro's job, not a join's side effect.
    LEFT JOIN silver.stages sg ON sg.id = f.stage_id
    LEFT JOIN fixtures_with_result fr
        ON fr.fixture_id = f.id AND fr._source = f._source
    -- League matches only; what counts varies by league (see the macro)
    WHERE silver.is_league_match(f.league_id, sg.type_developer_name)
),
coaches AS (
    SELECT fixture_id, team_id, coach_id
    FROM silver.fixture_coaches
),
formations AS (
    SELECT fixture_id, team_id, formation
    FROM silver.fixture_formations
),
participants AS (
    SELECT fixture_id, team_id, location, _source
    FROM silver.fixture_participants
),
match_teams AS (
    SELECT
        p.fixture_id,
        p.team_id,
        p.location,
        p._source,
        opp.team_id AS opponent_team_id
    FROM participants p
    JOIN participants opp
        ON opp.fixture_id = p.fixture_id
       AND opp._source    = p._source
       AND opp.location  != p.location
),
scores AS (
    SELECT
        fixture_id,
        team_id,
        _source,
        MAX(CASE WHEN description = 'CURRENT'  THEN goals END) AS goals_scored,
        MAX(CASE WHEN description = '1ST_HALF' THEN goals END) AS goals_ht_scored
    FROM silver.fixture_scores
    GROUP BY fixture_id, team_id, _source
),
score_corrections AS (
    SELECT fixture_id, team_id, goals_scored_corrected
    FROM silver.fixture_score_corrections
),
shootout_scores AS (
    -- Kicks converted in a penalty shootout. Distinct from a penalty scored in
    -- open play, which is an ordinary goal and already inside goals_scored.
    SELECT fixture_id, team_id, _source, goals AS shootout_goals
    FROM silver.fixture_scores
    WHERE description = 'PENALTY_SHOOTOUT'
),
fixtures_with_events AS (
    -- Whether the provider published a timeline for the fixture at all. The
    -- half-time count below needs it: "scored no first-half goal" and "has no
    -- events at all" both add up to zero, and only the first of those really
    -- means 0-0 at the break.
    SELECT DISTINCT fixture_id, _source
    FROM silver.fixture_events
),
first_half_goals AS (
    -- Goals scored before the interval, counted from the event stream because
    -- only Sportmonks publishes a 1ST_HALF score line. For Highlightly the
    -- clock is the one signal, and it stamps a first-half stoppage-time goal as
    -- minute 45 with an offset, so minute <= 45 is the whole first half.
    --
    -- Counted, not read: the missing score line used to land as a hard 0 on all
    -- 13k Highlightly rows, reading as "level at the break" for 100% of matches
    -- - present, plausible and wrong (#482). Counting instead agrees with the
    -- Sportmonks score line on 7,532 of 7,558 rows, and the 26 it misses are
    -- fixtures where the events themselves are misattributed, which is why the
    -- published line still wins wherever there is one.
    --
    -- Counting by the event's own team is right for own goals too: the provider
    -- attributes an OWNGOAL to the team AWARDED the goal (#425). Shootout kicks
    -- sit at minute 120 and cannot reach this window.
    SELECT
        fixture_id,
        team_id,
        _source,
        COUNT(*) AS fh_goals
    FROM silver.fixture_events
    WHERE type_developer_name IN ('GOAL', 'OWNGOAL', 'PENALTY')
      AND minute <= 45
    GROUP BY fixture_id, team_id, _source
),
extra_time_goals AS (
    -- Goals scored in extra time (minutes 91-120), counted from the event
    -- stream because only Sportmonks publishes an ET score line and only for
    -- three fixtures - the clock is the one signal both feeds carry.
    --
    -- Shootout kicks are excluded: Highlightly reports them as ordinary
    -- penalties at minute 120 with a stoppage offset.
    --
    -- Counting by the event's own team is right for own goals too: the
    -- provider attributes an OWNGOAL to the team AWARDED the goal (#425).
    SELECT
        fixture_id,
        team_id,
        _source,
        COUNT(*) AS et_goals
    FROM silver.fixture_events
    WHERE type_developer_name IN ('GOAL', 'OWNGOAL', 'PENALTY')
      AND minute BETWEEN 91 AND 120
      AND NOT (minute >= 120 AND COALESCE(extra_minute, 0) > 0)
    GROUP BY fixture_id, team_id, _source
),
stats AS (
    SELECT
        fixture_id,
        team_id,
        _source,
        -- measure_code, not Sportmonks type_id: it is the one measure
        -- vocabulary both providers speak (seeded per source in silver).
        -- Highlightly stat rows carry no type_id at all, so a type_id
        -- predicate would silently read zero rows for the new leagues.
        MAX(CASE WHEN measure_code = 'corners'        THEN value::INTEGER      END) AS corner_kicks,
        MAX(CASE WHEN measure_code = 'possession_pct' THEN value::DECIMAL(5,2) END) AS ball_possession_pct,
        MAX(CASE WHEN measure_code = 'red_cards'      THEN value::INTEGER      END) AS red_cards,
        MAX(CASE WHEN measure_code = 'yellow_cards'   THEN value::INTEGER      END) AS yellow_cards,
        -- Measures below exist only in the Highlightly feed. They are NULL for
        -- Denmark and Scotland permanently, and NULL for the Highlightly
        -- leagues before 2024 (the provider recorded 14-16 measures then, and
        -- no xG at all). NULL means "not recorded" and must never be read as
        -- zero: a mart that sums these across eras would report real absence
        -- as real nothing.
        -- Shooting
        MAX(CASE WHEN measure_code = 'shots_on_target'        THEN value::INTEGER      END) AS shots_on_target,
        MAX(CASE WHEN measure_code = 'shots_off_target'       THEN value::INTEGER      END) AS shots_off_target,
        MAX(CASE WHEN measure_code = 'shots_blocked'          THEN value::INTEGER      END) AS shots_blocked,
        MAX(CASE WHEN measure_code = 'shots_inside_box'       THEN value::INTEGER      END) AS shots_inside_box,
        MAX(CASE WHEN measure_code = 'shots_outside_box'      THEN value::INTEGER      END) AS shots_outside_box,
        -- shot accuracy is deliberately NOT stored: it is a non-additive ratio
        -- derivable from the shot counts above, so reports compute it and no
        -- one can mistakenly SUM() it. It remains available in silver.
        -- Expected values (2024 onwards only)
        MAX(CASE WHEN measure_code = 'expected_goals'         THEN value::DECIMAL(5,2) END) AS expected_goals,
        MAX(CASE WHEN measure_code = 'expected_assists'       THEN value::DECIMAL(5,2) END) AS expected_assists,
        MAX(CASE WHEN measure_code = 'big_chances_created'    THEN value::INTEGER      END) AS big_chances_created,
        MAX(CASE WHEN measure_code = 'key_passes'             THEN value::INTEGER      END) AS key_passes,
        -- Passing
        MAX(CASE WHEN measure_code = 'passes_total'           THEN value::INTEGER      END) AS passes_total,
        MAX(CASE WHEN measure_code = 'passes_successful'      THEN value::INTEGER      END) AS passes_successful,
        MAX(CASE WHEN measure_code = 'passes_failed'          THEN value::INTEGER      END) AS passes_failed,
        MAX(CASE WHEN measure_code = 'passes_final_third'     THEN value::INTEGER      END) AS passes_final_third,
        MAX(CASE WHEN measure_code = 'passes_opposition_half' THEN value::INTEGER      END) AS passes_opposition_half,
        MAX(CASE WHEN measure_code = 'passes_own_half'        THEN value::INTEGER      END) AS passes_own_half,
        MAX(CASE WHEN measure_code = 'passes_backward'        THEN value::INTEGER      END) AS passes_backward,
        MAX(CASE WHEN measure_code = 'long_passes'            THEN value::INTEGER      END) AS long_passes,
        MAX(CASE WHEN measure_code = 'long_passes_successful' THEN value::INTEGER      END) AS long_passes_successful,
        MAX(CASE WHEN measure_code = 'crosses'                THEN value::INTEGER      END) AS crosses,
        MAX(CASE WHEN measure_code = 'crosses_successful'     THEN value::INTEGER      END) AS crosses_successful,
        -- Duels and defending
        MAX(CASE WHEN measure_code = 'dribbles'               THEN value::INTEGER      END) AS dribbles,
        MAX(CASE WHEN measure_code = 'dribbles_successful'    THEN value::INTEGER      END) AS dribbles_successful,
        MAX(CASE WHEN measure_code = 'tackles'                THEN value::INTEGER      END) AS tackles,
        MAX(CASE WHEN measure_code = 'tackles_successful'     THEN value::INTEGER      END) AS tackles_successful,
        MAX(CASE WHEN measure_code = 'interceptions'          THEN value::INTEGER      END) AS interceptions,
        MAX(CASE WHEN measure_code = 'clearances'             THEN value::INTEGER      END) AS clearances,
        MAX(CASE WHEN measure_code = 'aerial_duels'           THEN value::INTEGER      END) AS aerial_duels,
        MAX(CASE WHEN measure_code = 'aerial_duels_successful' THEN value::INTEGER     END) AS aerial_duels_successful,
        MAX(CASE WHEN measure_code = 'goalkeeper_saves'       THEN value::INTEGER      END) AS goalkeeper_saves,
        -- Match flow and set pieces
        MAX(CASE WHEN measure_code = 'fouls'                  THEN value::INTEGER      END) AS fouls,
        MAX(CASE WHEN measure_code = 'offsides'               THEN value::INTEGER      END) AS offsides,
        MAX(CASE WHEN measure_code = 'attacks'                THEN value::INTEGER      END) AS attacks,
        MAX(CASE WHEN measure_code = 'free_kicks'             THEN value::INTEGER      END) AS free_kicks,
        MAX(CASE WHEN measure_code = 'goal_kicks'             THEN value::INTEGER      END) AS goal_kicks,
        MAX(CASE WHEN measure_code = 'throw_ins'              THEN value::INTEGER      END) AS throw_ins
    FROM silver.fixture_statistics
    GROUP BY fixture_id, team_id, _source
),
main_referee AS (
    -- type_id 6 is the Sportmonks code for the match referee. Highlightly
    -- reports exactly one official per match and no type at all, so gating on
    -- the code alone would silently leave every new-league match refereeless.
    SELECT
        fr.fixture_id,
        fr._source,
        fr.referee_id,
        -- folded through the same alias seed dim_referee uses, or a drifted
        -- spelling would fail to find its own dimension member
        COALESCE(a.canonical_name, fr.referee_name) AS referee_name
    FROM silver.fixture_referees fr
    LEFT JOIN silver.referee_name_aliases a ON a.alias_name = fr.referee_name
    WHERE (fr._source = 'sportmonks' AND fr.type_id = 6)
       OR (fr._source = 'highlightly' AND fr.referee_name IS NOT NULL)
),
src AS (
    SELECT
        f.fixture_id,
        f.league_id,
        f.starting_at,
        f.venue_id,
        f.venue_name,
        f.stage_type,
        f.stage_name,
        f.group_name,
        f.round_name,
        -- carried only to resolve the dimension joins below; the surrogate
        -- keys already encode provenance, so it never reaches the fact
        f._source,
        mt.team_id,
        mt.location,
        mt.opponent_team_id,
        mr.referee_id,
        mr.referee_name,
        f.is_finished,
        co.coach_id,
        fo.formation,
        CASE WHEN f.is_finished THEN COALESCE(scf.goals_scored_corrected, sc.goals_scored,  0) END AS goals_scored,
        CASE WHEN f.is_finished THEN COALESCE(oscf.goals_scored_corrected, osc.goals_scored, 0) END AS goals_conceded,
        -- Half-time goals: the provider's own score line where it publishes
        -- one, else counted off the event stream, else NULL. Deliberately not a
        -- bare COALESCE to 0 - see first_half_goals.
        CASE WHEN f.is_finished AND (sc.goals_ht_scored IS NOT NULL OR fwe.fixture_id IS NOT NULL)
             THEN COALESCE(sc.goals_ht_scored,  fhg.fh_goals,  0) END AS goals_ht_scored,
        CASE WHEN f.is_finished AND (osc.goals_ht_scored IS NOT NULL OR fwe.fixture_id IS NOT NULL)
             THEN COALESCE(osc.goals_ht_scored, ofhg.fh_goals, 0) END AS goals_ht_conceded,
        -- "of which" measures: both are already inside goals_scored, so they
        -- must never be added to it.
        CASE WHEN f.is_finished THEN COALESCE(etg.et_goals,  0) END AS goals_scored_extra_time,
        CASE WHEN f.is_finished THEN COALESCE(oetg.et_goals, 0) END AS goals_conceded_extra_time,
        -- A shootout is not part of the score: NULL when there wasn't one.
        ss.shootout_goals  AS goals_scored_penalty_shootout,
        oss.shootout_goals AS goals_conceded_penalty_shootout,
        CASE WHEN f.is_finished THEN COALESCE(st.corner_kicks,     0) END AS corner_kicks,
        CASE WHEN f.is_finished THEN st.ball_possession_pct          END AS ball_possession_pct,
        CASE WHEN f.is_finished THEN COALESCE(st.yellow_cards,     0) END AS yellow_cards,
        CASE WHEN f.is_finished THEN COALESCE(st.red_cards,        0) END AS red_cards,
        -- Deliberately no COALESCE to 0, unlike the four measures above: for
        -- these an absent stat row means the provider never recorded the
        -- measure, not that the value was zero.
        CASE WHEN f.is_finished THEN st.shots_on_target         END AS shots_on_target,
        CASE WHEN f.is_finished THEN st.shots_off_target        END AS shots_off_target,
        CASE WHEN f.is_finished THEN st.shots_blocked           END AS shots_blocked,
        CASE WHEN f.is_finished THEN st.shots_inside_box        END AS shots_inside_box,
        CASE WHEN f.is_finished THEN st.shots_outside_box       END AS shots_outside_box,
        CASE WHEN f.is_finished THEN st.expected_goals          END AS expected_goals,
        CASE WHEN f.is_finished THEN st.expected_assists        END AS expected_assists,
        CASE WHEN f.is_finished THEN st.big_chances_created     END AS big_chances_created,
        CASE WHEN f.is_finished THEN st.key_passes              END AS key_passes,
        CASE WHEN f.is_finished THEN st.passes_total            END AS passes_total,
        CASE WHEN f.is_finished THEN st.passes_successful       END AS passes_successful,
        CASE WHEN f.is_finished THEN st.passes_failed           END AS passes_failed,
        CASE WHEN f.is_finished THEN st.passes_final_third      END AS passes_final_third,
        CASE WHEN f.is_finished THEN st.passes_opposition_half  END AS passes_opposition_half,
        CASE WHEN f.is_finished THEN st.passes_own_half         END AS passes_own_half,
        CASE WHEN f.is_finished THEN st.passes_backward         END AS passes_backward,
        CASE WHEN f.is_finished THEN st.long_passes             END AS long_passes,
        CASE WHEN f.is_finished THEN st.long_passes_successful  END AS long_passes_successful,
        CASE WHEN f.is_finished THEN st.crosses                 END AS crosses,
        CASE WHEN f.is_finished THEN st.crosses_successful      END AS crosses_successful,
        CASE WHEN f.is_finished THEN st.dribbles                END AS dribbles,
        CASE WHEN f.is_finished THEN st.dribbles_successful     END AS dribbles_successful,
        CASE WHEN f.is_finished THEN st.tackles                 END AS tackles,
        CASE WHEN f.is_finished THEN st.tackles_successful      END AS tackles_successful,
        CASE WHEN f.is_finished THEN st.interceptions           END AS interceptions,
        CASE WHEN f.is_finished THEN st.clearances              END AS clearances,
        CASE WHEN f.is_finished THEN st.aerial_duels            END AS aerial_duels,
        CASE WHEN f.is_finished THEN st.aerial_duels_successful END AS aerial_duels_successful,
        CASE WHEN f.is_finished THEN st.goalkeeper_saves        END AS goalkeeper_saves,
        CASE WHEN f.is_finished THEN st.fouls                   END AS fouls,
        CASE WHEN f.is_finished THEN st.offsides                END AS offsides,
        CASE WHEN f.is_finished THEN st.attacks                 END AS attacks,
        CASE WHEN f.is_finished THEN st.free_kicks              END AS free_kicks,
        CASE WHEN f.is_finished THEN st.goal_kicks              END AS goal_kicks,
        CASE WHEN f.is_finished THEN st.throw_ins               END AS throw_ins
    FROM all_fixtures f
    JOIN  match_teams       mt   ON mt.fixture_id  = f.fixture_id AND mt._source = f._source
    LEFT JOIN scores              sc   ON sc.fixture_id = f.fixture_id AND sc._source = f._source AND sc.team_id = mt.team_id
    LEFT JOIN scores              osc  ON osc.fixture_id = f.fixture_id AND osc._source = f._source AND osc.team_id = mt.opponent_team_id
    LEFT JOIN score_corrections   scf  ON scf.fixture_id = f.fixture_id AND f._source = 'sportmonks' AND scf.team_id = mt.team_id
    LEFT JOIN score_corrections   oscf ON oscf.fixture_id = f.fixture_id AND f._source = 'sportmonks' AND oscf.team_id = mt.opponent_team_id
    LEFT JOIN stats         st   ON st.fixture_id = f.fixture_id AND st._source = f._source AND st.team_id = mt.team_id
    LEFT JOIN shootout_scores   ss   ON ss.fixture_id  = f.fixture_id AND ss.team_id  = mt.team_id          AND ss._source  = f._source
    LEFT JOIN shootout_scores   oss  ON oss.fixture_id = f.fixture_id AND oss.team_id = mt.opponent_team_id AND oss._source = f._source
    LEFT JOIN first_half_goals  fhg  ON fhg.fixture_id = f.fixture_id AND fhg.team_id = mt.team_id          AND fhg._source = f._source
    LEFT JOIN first_half_goals  ofhg ON ofhg.fixture_id = f.fixture_id AND ofhg.team_id = mt.opponent_team_id AND ofhg._source = f._source
    LEFT JOIN fixtures_with_events fwe ON fwe.fixture_id = f.fixture_id AND fwe._source = f._source
    LEFT JOIN extra_time_goals  etg  ON etg.fixture_id = f.fixture_id AND etg.team_id = mt.team_id          AND etg._source = f._source
    LEFT JOIN extra_time_goals  oetg ON oetg.fixture_id = f.fixture_id AND oetg.team_id = mt.opponent_team_id AND oetg._source = f._source
    LEFT JOIN main_referee  mr   ON mr.fixture_id  = f.fixture_id AND mr._source = f._source
    LEFT JOIN coaches       co   ON co.fixture_id = f.fixture_id AND f._source = 'sportmonks' AND co.team_id = mt.team_id
    LEFT JOIN formations    fo   ON fo.fixture_id = f.fixture_id AND f._source = 'sportmonks' AND fo.team_id = mt.team_id
)
SELECT
    COALESCE(dd.date_sk,           -1) AS date_sk,
    COALESCE(dt_time.time_sk,      -1) AS time_sk,
    COALESCE(dteam.team_sk,        -1) AS team_sk,
    COALESCE(dopp.opponent_team_sk,-1) AS opponent_team_sk,
    COALESCE(dl.league_sk,         -1) AS league_sk,
    COALESCE(ds.stadium_sk,        -1) AS stadium_sk,
    COALESCE(dr.referee_sk,        -1) AS referee_sk,
    COALESCE(dm.match_sk,          -1) AS match_sk,
    COALESCE(dc.coach_sk,          -1) AS coach_sk,
    COALESCE(df.formation_sk,      -1) AS formation_sk,
    CASE src.location
        WHEN 'home' THEN 1
        WHEN 'away' THEN 2
        ELSE -1
    END                                AS team_side_sk,
    CASE
        WHEN NOT src.is_finished                        THEN 4
        WHEN src.goals_scored > src.goals_conceded      THEN 1
        WHEN src.goals_scored = src.goals_conceded      THEN 2
        ELSE                                                 3
    END                                AS match_result_sk,
    CASE
        WHEN NOT src.is_finished                   THEN NULL
        -- Knockout phases inside a league (e.g. a title play-off) are league
        -- matches but put nothing on the table -> NULL, not 0.
        WHEN NOT silver.awards_league_points(src.league_id, src.stage_type, src.stage_name,
                                        src.group_name, src.round_name)
                                                   THEN NULL
        WHEN src.goals_scored > src.goals_conceded THEN 3
        WHEN src.goals_scored = src.goals_conceded THEN 1
        ELSE                                            0
    END                                AS points_earned,
    src.goals_scored,
    src.goals_conceded,
    src.goals_ht_scored,
    src.goals_ht_conceded,
    src.goals_scored_extra_time,
    src.goals_conceded_extra_time,
    src.goals_scored_penalty_shootout,
    src.goals_conceded_penalty_shootout,
    src.corner_kicks,
    src.ball_possession_pct,
    src.yellow_cards,
    src.red_cards,
    src.shots_on_target,
    src.shots_off_target,
    src.shots_blocked,
    src.shots_inside_box,
    src.shots_outside_box,
    src.expected_goals,
    src.expected_assists,
    src.big_chances_created,
    src.key_passes,
    src.passes_total,
    src.passes_successful,
    src.passes_failed,
    src.passes_final_third,
    src.passes_opposition_half,
    src.passes_own_half,
    src.passes_backward,
    src.long_passes,
    src.long_passes_successful,
    src.crosses,
    src.crosses_successful,
    src.dribbles,
    src.dribbles_successful,
    src.tackles,
    src.tackles_successful,
    src.interceptions,
    src.clearances,
    src.aerial_duels,
    src.aerial_duels_successful,
    src.goalkeeper_saves,
    src.fouls,
    src.offsides,
    src.attacks,
    src.free_kicks,
    src.goal_kicks,
    src.throw_ins
FROM src
LEFT JOIN gold.dim_date          dd      ON dd.date              = src.starting_at::DATE
LEFT JOIN gold.dim_time          dt_time ON dt_time.time_sk      = EXTRACT(hour FROM (src.starting_at::TIMESTAMP AT TIME ZONE 'UTC') AT TIME ZONE silver.league_local_tz(src.league_id))::INTEGER
-- Provider-keyed dims match on (natural key, _source): an id identifies an
-- entity only within the feed that minted it.
LEFT JOIN gold.dim_team          dteam   ON dteam.team_id        = src.team_id             AND dteam._source = src._source
LEFT JOIN gold.dim_opponent_team dopp    ON dopp.opponent_team_id = src.opponent_team_id   AND dopp._source  = src._source
LEFT JOIN gold.dim_league        dl      ON dl.league_id         = src.league_id           AND dl._source    = src._source
-- likewise on the durable key: Highlightly names its grounds but mints no
-- venue id, so the fixture's venue_name is the identity
LEFT JOIN gold.dim_stadium       ds      ON ds.stadium_key       = COALESCE(silver.canonical_venue_id(src.venue_id)::VARCHAR, src.venue_name) AND ds._source = src._source
-- resolved on the durable key: Highlightly mints no referee id, so its
-- officials are identified by name
LEFT JOIN gold.dim_referee       dr      ON dr.referee_key       = COALESCE(src.referee_id::VARCHAR, src.referee_name) AND dr._source = src._source
LEFT JOIN gold.dim_match          dm      ON dm.match_id          = src.fixture_id         AND dm._source    = src._source
LEFT JOIN gold.dim_coach          dc      ON dc.coach_id          = src.coach_id           AND dc._source    = src._source
LEFT JOIN gold.dim_formation      df      ON df.formation         = src.formation
