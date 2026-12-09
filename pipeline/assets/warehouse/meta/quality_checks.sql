/* @bruin
name: meta.quality_checks
type: duckdb.sql
materialization:
  type: view
depends:
- bronze.highlightly__match_details
- bronze.highlightly__matches
- bronze.highlightly__standings
- bronze.sportmonks__core_continents
- bronze.sportmonks__core_countries
- bronze.sportmonks__core_regions
- bronze.sportmonks__league
- bronze.sportmonks__rivals
- bronze.sportmonks__rounds
- bronze.sportmonks__seasons
- bronze.sportmonks__stages
- bronze.sportmonks__states
- bronze.sportmonks__teams
- bronze.sportmonks__tv_stations
- bronze.sportmonks__types
- bronze.sportmonks__venues
- gold.dim_appearance_type
- gold.dim_coach
- gold.dim_date
- gold.dim_formation
- gold.dim_league
- gold.dim_match
- gold.dim_match_event_type
- gold.dim_match_minute
- gold.dim_match_result
- gold.dim_opponent_team
- gold.dim_persona
- gold.dim_player
- gold.dim_position
- gold.dim_referee
- gold.dim_stadium
- gold.dim_team
- gold.dim_team_side
- gold.dim_time
- gold.dim_transfer_partner_team
- gold.dim_transfer_status
- gold.dim_transfer_type
- gold.fct_match_discussions
- gold.fct_match_events
- gold.fct_match_predictions
- gold.fct_player_appearances
- gold.fct_team_matches
- gold.fct_team_transfers
- silver.event_types_highlightly
- silver.fixture_coaches
- silver.fixture_lineups
- silver.fixture_participants
- silver.fixture_score_corrections
- silver.fixture_scores
- silver.fixtures
- silver.standings
- silver.stat_measure_codes_highlightly
- silver.transfers
custom_checks:
- name: assert_completed_matches_have_fact_rows
  query: |-
    -- Every match in dim_match with a known result must have rows in fct_team_matches.
    -- A missing match means a broken incremental load silently dropped finished data.
    SELECT dm.match_sk, dm.match_name
    FROM gold.dim_match dm
    WHERE dm.match_sk > 0
      AND dm.match_status IN ('Full Time', 'After Extra Time', 'After Penalties')
      AND dm.match_sk NOT IN (SELECT DISTINCT match_sk FROM gold.fct_team_matches WHERE match_sk > 0)
  count: 0
- name: assert_dimension_dummy_rows
  query: |-
    -- Every dimension with FK references in the fact tables must have sentinel rows
    -- -1 (Unknown) and -2 (Not Applicable). Missing sentinels mean unresolved FKs
    -- silently disappear from dimension joins.
    SELECT 'dim_team'        AS dim_name, expected_sk FROM (VALUES (-1), (-2)) t(expected_sk)
    WHERE expected_sk NOT IN (SELECT team_sk         FROM gold.dim_team)
    UNION ALL
    SELECT 'dim_match',        expected_sk FROM (VALUES (-1), (-2)) t(expected_sk)
    WHERE expected_sk NOT IN (SELECT match_sk        FROM gold.dim_match)
    UNION ALL
    SELECT 'dim_league',       expected_sk FROM (VALUES (-1), (-2)) t(expected_sk)
    WHERE expected_sk NOT IN (SELECT league_sk       FROM gold.dim_league)
    UNION ALL
    SELECT 'dim_stadium',      expected_sk FROM (VALUES (-1), (-2)) t(expected_sk)
    WHERE expected_sk NOT IN (SELECT stadium_sk      FROM gold.dim_stadium)
    UNION ALL
    SELECT 'dim_referee',      expected_sk FROM (VALUES (-1), (-2)) t(expected_sk)
    WHERE expected_sk NOT IN (SELECT referee_sk      FROM gold.dim_referee)
    UNION ALL
    SELECT 'dim_match_result', expected_sk FROM (VALUES (-1), (-2)) t(expected_sk)
    WHERE expected_sk NOT IN (SELECT match_result_sk FROM gold.dim_match_result)
    UNION ALL
    SELECT 'dim_team_side',    expected_sk FROM (VALUES (-1), (-2)) t(expected_sk)
    WHERE expected_sk NOT IN (SELECT team_side_sk    FROM gold.dim_team_side)
    UNION ALL
    SELECT 'dim_player',       expected_sk FROM (VALUES (-1), (-2)) t(expected_sk)
    WHERE expected_sk NOT IN (SELECT player_sk       FROM gold.dim_player)
    UNION ALL
    SELECT 'dim_coach',        expected_sk FROM (VALUES (-1), (-2)) t(expected_sk)
    WHERE expected_sk NOT IN (SELECT coach_sk        FROM gold.dim_coach)
    UNION ALL
    SELECT 'dim_formation',    expected_sk FROM (VALUES (-1), (-2)) t(expected_sk)
    WHERE expected_sk NOT IN (SELECT formation_sk    FROM gold.dim_formation)
    UNION ALL
    SELECT 'dim_position',     expected_sk FROM (VALUES (-1), (-2)) t(expected_sk)
    WHERE expected_sk NOT IN (SELECT position_sk     FROM gold.dim_position)
    UNION ALL
    SELECT 'dim_transfer_type',   expected_sk FROM (VALUES (-1), (-2)) t(expected_sk)
    WHERE expected_sk NOT IN (SELECT transfer_type_sk   FROM gold.dim_transfer_type)
    UNION ALL
    SELECT 'dim_transfer_status', expected_sk FROM (VALUES (-1), (-2)) t(expected_sk)
    WHERE expected_sk NOT IN (SELECT transfer_status_sk FROM gold.dim_transfer_status)
    UNION ALL
    SELECT 'dim_match_event_type', expected_sk FROM (VALUES (-1), (-2)) t(expected_sk)
    WHERE expected_sk NOT IN (SELECT match_event_type_sk FROM gold.dim_match_event_type)
    UNION ALL
    SELECT 'dim_match_minute', expected_sk FROM (VALUES (-1), (-2)) t(expected_sk)
    WHERE expected_sk NOT IN (SELECT match_minute_sk FROM gold.dim_match_minute)
    UNION ALL
    SELECT 'dim_date', expected_sk FROM (VALUES (-1), (-2)) t(expected_sk)
    WHERE expected_sk NOT IN (SELECT date_sk FROM gold.dim_date)
  count: 0
- name: assert_fct_match_events_fk_integrity
  query: |-
    -- Every event must resolve to a real match, date, league and event type.
    -- (team/player/referee/minute may legitimately be Unknown or Not Applicable:
    -- bench cards and situational VAR reviews have no player by nature, and
    -- contradictory source periods resolve to the Unknown minute.)
    -- An unresolved match_event_type_sk means the provider introduced a brand-new event
    -- type that dim_match_event_type must be extended with.
    SELECT 'match_sk'      AS fk, match_event_type_sk, match_minute_sk FROM gold.fct_match_events
    WHERE match_sk = -1
    UNION ALL
    SELECT 'date_sk',             match_event_type_sk, match_minute_sk FROM gold.fct_match_events
    WHERE date_sk = -1
    UNION ALL
    SELECT 'league_sk',           match_event_type_sk, match_minute_sk FROM gold.fct_match_events
    WHERE league_sk = -1
    UNION ALL
    SELECT 'match_event_type_sk',       match_event_type_sk, match_minute_sk FROM gold.fct_match_events
    WHERE match_event_type_sk = -1
  count: 0
- name: assert_fct_match_events_scores_reconcile
  query: |-
    -- Cross-fact conformance: the final running score derived from the event
    -- stream must equal the goals fct_team_matches reports for the same match.
    -- A mismatch means missing/unattributed goal events or a broken carry-forward.
    -- Fixtures with manual score corrections are excluded: their official score
    -- deliberately disagrees with the raw event stream.
    WITH corrected_matches AS (
        SELECT DISTINCT dm.match_sk
        FROM silver.fixture_score_corrections c
        JOIN gold.dim_match dm ON dm.match_id = c.fixture_id
    ),
    event_scores AS (
        SELECT
            match_sk,
            MAX(home_score_after_event) AS home_goals,
            MAX(away_score_after_event) AS away_goals
        FROM gold.fct_match_events
        WHERE match_sk > 0
        GROUP BY match_sk
    ),
    reported_scores AS (
        SELECT
            match_sk,
            MAX(CASE WHEN team_side_sk = 1 THEN goals_scored END) AS home_goals,
            MAX(CASE WHEN team_side_sk = 2 THEN goals_scored END) AS away_goals
        FROM gold.fct_team_matches
        WHERE match_sk > 0
        GROUP BY match_sk
    )
    SELECT
        es.match_sk,
        es.home_goals AS event_home_goals,
        rs.home_goals AS reported_home_goals,
        es.away_goals AS event_away_goals,
        rs.away_goals AS reported_away_goals
    FROM event_scores es
    JOIN reported_scores rs ON rs.match_sk = es.match_sk
    WHERE es.match_sk NOT IN (SELECT match_sk FROM corrected_matches)
      AND (es.home_goals != rs.home_goals OR es.away_goals != rs.away_goals)
  count: 0
  blocking: false
- name: assert_fct_match_predictions_fk_integrity
  query: |-
    -- Every prediction must resolve to real dimension rows (not Unknown/-1).
    -- An unresolved FK means the producer predicted a fixture the warehouse does
    -- not know, or a dimension join broke — either way the prediction would
    -- otherwise vanish or mislead silently in reporting.
    SELECT 'date_sk'          AS fk, match_sk FROM gold.fct_match_predictions
    WHERE date_sk = -1
    UNION ALL
    SELECT 'team_sk',          match_sk FROM gold.fct_match_predictions
    WHERE team_sk = -1
    UNION ALL
    SELECT 'opponent_team_sk', match_sk FROM gold.fct_match_predictions
    WHERE opponent_team_sk = -1
    UNION ALL
    SELECT 'league_sk',        match_sk FROM gold.fct_match_predictions
    WHERE league_sk = -1
    UNION ALL
    SELECT 'match_sk',         match_sk FROM gold.fct_match_predictions
    WHERE match_sk = -1
  count: 0
- name: assert_fct_match_predictions_two_rows_per_match
  query: |-
    -- Every predicted match must have exactly 2 rows: home + away perspective.
    -- One row means a missing participant leg; more means a broken incremental merge.
    SELECT match_sk, count(*) AS row_count
    FROM gold.fct_match_predictions
    WHERE match_sk > 0
    GROUP BY match_sk
    HAVING count(*) != 2
  count: 0
- name: assert_fct_match_predictions_valid_probabilities
  query: |-
    -- A prediction row is only trustworthy if its probabilities are possible:
    -- each within [0, 1], the three summing to 1, and predicted_points consistent
    -- with them (3·win + 1·draw). Violations mean producer garbage reached gold
    -- and must block the publish.
    SELECT match_sk, team_side_sk, win_probability, draw_probability, loss_probability, predicted_points
    FROM gold.fct_match_predictions
    WHERE win_probability  NOT BETWEEN 0 AND 1
       OR draw_probability NOT BETWEEN 0 AND 1
       OR loss_probability NOT BETWEEN 0 AND 1
       OR ABS(win_probability + draw_probability + loss_probability - 1) > 0.001
       OR ABS(predicted_points - (3 * win_probability + draw_probability)) > 0.001
  count: 0
- name: assert_fct_player_appearances_fk_integrity
  query: |-
    -- For real appearances (not sentinel rows), player_sk, team_sk, and match_sk
    -- must resolve to real dimension rows (not Unknown/-1).
    SELECT 'player_sk' AS fk, match_sk, player_sk FROM gold.fct_player_appearances
    WHERE match_sk > 0 AND player_sk = -1
    UNION ALL
    SELECT 'team_sk',   match_sk, player_sk FROM gold.fct_player_appearances
    WHERE match_sk > 0 AND team_sk = -1
    UNION ALL
    SELECT 'match_sk',  match_sk, player_sk FROM gold.fct_player_appearances
    WHERE player_sk > 0 AND match_sk = -1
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
- name: assert_fct_team_transfers_fk_integrity
  query: |-
    -- The subject club and the type/status descriptors must always resolve to a real
    -- row. team_sk = -1 means a transfer's own club went unresolved; transfer_type_sk
    -- or transfer_status_sk = -1 means an unmapped source value slipped through.
    -- (transfer_partner_team_sk, player_sk and date_sk may legitimately be -1/-2:
    -- unknown counterparty, an un-ingested player, or a pre-1900s..pre-dim_date date.)
    SELECT 'team_sk'            AS fk, transfer_id FROM gold.fct_team_transfers WHERE team_sk = -1
    UNION ALL
    SELECT 'transfer_type_sk',       transfer_id FROM gold.fct_team_transfers WHERE transfer_type_sk = -1
    UNION ALL
    SELECT 'transfer_status_sk',     transfer_id FROM gold.fct_team_transfers WHERE transfer_status_sk = -1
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
- name: assert_gk_goals_conceded_reconcile
  query: |-
    -- Goalkeeper goals_conceded summed per team-match must equal the team's
    -- goals_conceded in fct_team_matches. Guards the goals_against_team event
    -- derivation (issue #427: own-goal misattribution + excluded penalties).
    -- Severity warn: ~34 team-matches have residual event-stream gaps (missing
    -- or team-misattributed goal events in the source) that cannot be derived.
    WITH gk_conceded AS (
        SELECT match_sk, team_sk, SUM(goals_conceded) AS gk_goals_conceded
        FROM gold.fct_player_appearances
        WHERE goals_conceded IS NOT NULL AND match_sk > 0
        GROUP BY match_sk, team_sk
    )
    SELECT
        g.match_sk,
        g.team_sk,
        g.gk_goals_conceded,
        t.goals_conceded AS team_goals_conceded
    FROM gk_conceded g
    JOIN gold.fct_team_matches t
        ON t.match_sk = g.match_sk AND t.team_sk = g.team_sk
    WHERE g.gk_goals_conceded != t.goals_conceded
  count: 0
  blocking: false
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
- name: assert_min_row_counts
  query: |-
    -- Volume floor check: a bad full-refresh or wipe would produce absurdly low counts.
    -- Thresholds are well below current actuals so legitimate data never fails this test.
    SELECT 'dim_team'              AS model, count(*) AS actual,  10 AS min_expected FROM gold.dim_team     WHERE team_sk > 0 HAVING count(*) < 10
    UNION ALL
    SELECT 'dim_match',                      count(*),           1000               FROM gold.dim_match    WHERE match_sk > 0 HAVING count(*) < 1000
    UNION ALL
    SELECT 'dim_player',                     count(*),           500                FROM gold.dim_player   WHERE player_sk > 0 HAVING count(*) < 500
    UNION ALL
    SELECT 'fct_team_matches',               count(*),           2000               FROM gold.fct_team_matches WHERE match_sk > 0 HAVING count(*) < 2000
    UNION ALL
    SELECT 'fct_player_appearances',         count(*),           20000              FROM gold.fct_player_appearances WHERE match_sk > 0 HAVING count(*) < 20000
    UNION ALL
    SELECT 'fct_team_transfers',             count(*),           3000               FROM gold.fct_team_transfers WHERE team_sk > 0 HAVING count(*) < 3000
    UNION ALL
    SELECT 'fct_match_events',               count(*),           30000              FROM gold.fct_match_events WHERE match_sk > 0 HAVING count(*) < 30000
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
- name: assert_no_negative_player_stats
  query: |-
    -- All player counting stats must be non-negative. Negative values indicate
    -- a corrupted type_id pivot or bad API data.
    SELECT match_sk, player_sk, col
    FROM gold.fct_player_appearances
    UNPIVOT (val FOR col IN (
        goals_scored, own_goals, assists,
        shots_total, shots_on_target, shots_off_target, shots_blocked,
        passes_total, passes_accurate, key_passes,
        tackles, clearances, interceptions, aerials_won, aerials_lost, blocks,
        duels_total, duels_won, dribbles_attempts, dribbles_completed,
        fouls_committed, fouls_drawn, yellow_cards, red_cards, offsides,
        minutes_played
    ))
    WHERE val < 0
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
- name: assert_player_minutes_in_range
  query: |-
    -- Player minutes must be between 0 and 120 (90 min + 30 min extra time).
    -- Values outside this range indicate a data pipeline error.
    SELECT match_sk, player_sk, minutes_played
    FROM gold.fct_player_appearances
    WHERE minutes_played < 0 OR minutes_played > 120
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
- name: assert_fixture_coaches_one_per_team
  query: |-
    -- At most one match-day coach per team per fixture.
    -- More means a coach change left the outgoing coach behind, which fans out
    -- every gold fact joining coaches on (fixture_id, team_id).
    SELECT fixture_id, team_id, count(*) AS coach_count
    FROM silver.fixture_coaches
    GROUP BY fixture_id, team_id
    HAVING count(*) > 1
  count: 0
- name: assert_fixture_lineups_eleven_starters
  query: |-
    -- At most eleven starters per team per fixture.
    -- More means a reissued lineup left its superseded rows behind: gold ranks a
    -- pre-match starter above the bench row that replaced them, so the XI grows
    -- past eleven and can field two goalkeepers.
    -- Fewer is not asserted - Sportmonks ships the occasional ten-man lineup.
    SELECT fixture_id, team_id, count(*) AS starter_rows
    FROM silver.fixture_lineups
    WHERE type_id = 11
    GROUP BY fixture_id, team_id
    HAVING count(*) > 11
  count: 0
- name: assert_fixture_participants_two_per_match
  query: |-
    -- Every fixture must have exactly 2 participants: one home, one away.
    -- Fewer means a team went missing from the API response.
    SELECT fixture_id, count(*) AS participant_count
    FROM silver.fixture_participants
    GROUP BY fixture_id
    HAVING count(*) != 2
  count: 0
- name: assert_halftime_leq_fulltime
  query: |-
    -- Halftime goals can never exceed fulltime goals.
    -- Rewritten to use fixture_scores since the new silver model stores scores separately.
    -- Severity warn: a handful of fixtures have known Sportmonks score corruption where
    -- CURRENT does not equal 1ST_HALF + 2ND_HALF.
    WITH scores AS (
        SELECT
            fixture_id,
            side,
            MAX(CASE WHEN description = 'CURRENT'  THEN goals END) AS goals_ft,
            MAX(CASE WHEN description = '1ST_HALF' THEN goals END) AS goals_ht
        FROM silver.fixture_scores
        GROUP BY fixture_id, side
    )
    SELECT s.fixture_id, s.side, s.goals_ht, s.goals_ft
    FROM scores s
    JOIN silver.fixtures f ON f.id = s.fixture_id
    WHERE f.state_developer_name IN ('FT', 'FT_PEN', 'AET')
      AND s.goals_ht IS NOT NULL
      AND s.goals_ft IS NOT NULL
      AND s.goals_ht > s.goals_ft
  count: 0
  blocking: false
- name: assert_highlightly_event_types_mapped
  query: |-
    -- Every event type string Highlightly emits should exist in the
    -- event_types_highlightly seed; an unmapped type lands in silver with NULL
    -- type_id/type_developer_name and is invisible to gold until mapped.
    -- Severity warn: vocabulary drift is expected provider behaviour, not
    -- corruption - patch the seed within the 7-day re-pull window and the rows
    -- heal on the next overwrite; older stragglers need a (safe) full refresh.
    WITH ev AS (
        SELECT unnest(json_transform(raw_json::VARCHAR, '{"events": ["JSON"]}').events) AS event
        FROM bronze.highlightly__match_details
        WHERE json_array_length(json_extract(raw_json::VARCHAR, '$.events')) > 0
    )
    SELECT (ev.event->>'type') AS unmapped_type, COUNT(*) AS n
    FROM ev
    LEFT JOIN silver.event_types_highlightly et
        ON et.highlightly_type = (ev.event->>'type')
    WHERE et.highlightly_type IS NULL
    GROUP BY 1
  count: 0
  blocking: false
- name: assert_highlightly_stat_names_mapped
  query: |-
    -- Every statistics displayName Highlightly emits should exist in the
    -- stat_measure_codes_highlightly seed; an unmapped name lands in silver with
    -- NULL measure_code and is unreachable by gold until mapped.
    -- Severity warn: the measure set has grown every era (14 -> 23 -> 40), so new
    -- names are expected - patch the seed within the 7-day re-pull window and the
    -- rows heal on the next overwrite; older stragglers need a (safe) full refresh.
    WITH stats AS (
        SELECT unnest(json_transform(raw_json::VARCHAR, '{"statistics": [{"team": "JSON", "statistics": [{"value": "DOUBLE", "displayName": "VARCHAR"}]}]}').statistics) AS team_stats
        FROM bronze.highlightly__match_details
        WHERE json_array_length(json_extract(raw_json::VARCHAR, '$.statistics')) > 0
    )
    SELECT s.displayName AS unmapped_display_name, COUNT(*) AS n
    FROM stats, unnest(stats.team_stats.statistics) AS t(s)
    LEFT JOIN silver.stat_measure_codes_highlightly hm
        ON hm.display_name = s.displayName
    WHERE hm.display_name IS NULL
    GROUP BY 1
  count: 0
  blocking: false
- name: assert_standings_played_equals_wdl
  query: |-
    -- A team's played count must equal wins + draws + losses.
    SELECT team_id, team_name, season_id, overall_played, overall_won, overall_draw, overall_lost,
           overall_won + overall_draw + overall_lost AS wdl_sum
    FROM silver.standings
    WHERE overall_played IS NOT NULL
      AND overall_won    IS NOT NULL
      AND overall_draw   IS NOT NULL
      AND overall_lost   IS NOT NULL
      AND overall_played != overall_won + overall_draw + overall_lost
  count: 0
- name: assert_transfers_distinct_teams
  query: |-
    -- A transfer always moves a player between two different clubs; the source and
    -- destination team can never be the same. Both sides may legitimately be null
    -- (counterparty club outside our scope), so only flag rows where both are set
    -- and equal.
    SELECT id, player_name, from_team_id, to_team_id
    FROM silver.transfers
    WHERE from_team_id IS NOT NULL
      AND to_team_id IS NOT NULL
      AND from_team_id = to_team_id
  count: 0
- name: sportmonks__types_freshness
  query: SELECT 1 FROM bronze.sportmonks__types HAVING coalesce(max(_ingested_at) < current_timestamp - INTERVAL '49 hours',
    true)
  count: 0
- name: sportmonks__states_freshness
  query: SELECT 1 FROM bronze.sportmonks__states HAVING coalesce(max(_ingested_at) < current_timestamp - INTERVAL '49 hours',
    true)
  count: 0
- name: sportmonks__tv_stations_freshness
  query: SELECT 1 FROM bronze.sportmonks__tv_stations HAVING coalesce(max(_ingested_at) < current_timestamp - INTERVAL '49
    hours', true)
  count: 0
- name: sportmonks__league_freshness
  query: SELECT 1 FROM bronze.sportmonks__league HAVING coalesce(max(_ingested_at) < current_timestamp - INTERVAL '49 hours',
    true)
  count: 0
- name: sportmonks__seasons_freshness
  query: SELECT 1 FROM bronze.sportmonks__seasons HAVING coalesce(max(_ingested_at) < current_timestamp - INTERVAL '49 hours',
    true)
  count: 0
- name: sportmonks__stages_freshness
  query: SELECT 1 FROM bronze.sportmonks__stages HAVING coalesce(max(_ingested_at) < current_timestamp - INTERVAL '49 hours',
    true)
  count: 0
- name: sportmonks__rounds_freshness
  query: SELECT 1 FROM bronze.sportmonks__rounds HAVING coalesce(max(_ingested_at) < current_timestamp - INTERVAL '49 hours',
    true)
  count: 0
- name: sportmonks__teams_freshness
  query: SELECT 1 FROM bronze.sportmonks__teams HAVING coalesce(max(_ingested_at) < current_timestamp - INTERVAL '49 hours',
    true)
  count: 0
- name: sportmonks__venues_freshness
  query: SELECT 1 FROM bronze.sportmonks__venues HAVING coalesce(max(_ingested_at) < current_timestamp - INTERVAL '49 hours',
    true)
  count: 0
- name: sportmonks__rivals_freshness
  query: SELECT 1 FROM bronze.sportmonks__rivals HAVING coalesce(max(_ingested_at) < current_timestamp - INTERVAL '49 hours',
    true)
  count: 0
- name: sportmonks__core_continents_freshness
  query: SELECT 1 FROM bronze.sportmonks__core_continents HAVING coalesce(max(_ingested_at) < current_timestamp - INTERVAL
    '49 hours', true)
  count: 0
- name: sportmonks__core_countries_freshness
  query: SELECT 1 FROM bronze.sportmonks__core_countries HAVING coalesce(max(_ingested_at) < current_timestamp - INTERVAL
    '49 hours', true)
  count: 0
- name: sportmonks__core_regions_freshness
  query: SELECT 1 FROM bronze.sportmonks__core_regions HAVING coalesce(max(_ingested_at) < current_timestamp - INTERVAL '49
    hours', true)
  count: 0
- name: highlightly__matches_freshness
  query: SELECT 1 FROM bronze.highlightly__matches HAVING coalesce(max(_ingested_at) < current_timestamp - INTERVAL '49 hours',
    true)
  count: 0
- name: highlightly__standings_freshness
  query: SELECT 1 FROM bronze.highlightly__standings HAVING coalesce(max(_ingested_at) < current_timestamp - INTERVAL '49
    hours', true)
  count: 0
@bruin */

SELECT true AS ready
