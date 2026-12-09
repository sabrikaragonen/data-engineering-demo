/* @bruin
name: silver.stat_measure_codes_highlightly
type: duckdb.sql
materialization:
  type: table
@bruin */

SELECT * FROM (VALUES
    ('Possession', 'possession_pct', 100::BIGINT),
    ('Blocked shots', 'shots_blocked', 1::BIGINT),
    ('Shots on target', 'shots_on_target', 1::BIGINT),
    ('Fouls', 'fouls', 1::BIGINT),
    ('Corners', 'corners', 1::BIGINT),
    ('Shots off target', 'shots_off_target', 1::BIGINT),
    ('Successful passes', 'passes_successful', 1::BIGINT),
    ('Failed passes', 'passes_failed', 1::BIGINT),
    ('Total passes', 'passes_total', 1::BIGINT),
    ('Shots outside penalty area', 'shots_outside_box', 1::BIGINT),
    ('Shots within penalty area', 'shots_inside_box', 1::BIGINT),
    ('Goalkeeper saves', 'goalkeeper_saves', 1::BIGINT),
    ('Yellow cards', 'yellow_cards', 1::BIGINT),
    ('Offsides', 'offsides', 1::BIGINT),
    ('Shots accuracy', 'shot_accuracy_pct', 100::BIGINT),
    ('Red cards', 'red_cards', 1::BIGINT),
    ('Free Kicks', 'free_kicks', 1::BIGINT),
    ('Goal Kicks', 'goal_kicks', 1::BIGINT),
    ('Throw-Ins', 'throw_ins', 1::BIGINT),
    ('Big Chances Created', 'big_chances_created', 1::BIGINT),
    ('Expected Goals', 'expected_goals', 1::BIGINT),
    ('Tackles', 'tackles', 1::BIGINT),
    ('Crosses', 'crosses', 1::BIGINT),
    ('Expected Assists', 'expected_assists', 1::BIGINT),
    ('Passes Into Final Third', 'passes_final_third', 1::BIGINT),
    ('Backward Passes', 'passes_backward', 1::BIGINT),
    ('Successful Long Passes', 'long_passes_successful', 1::BIGINT),
    ('Dribbles', 'dribbles', 1::BIGINT),
    ('Successful Tackles', 'tackles_successful', 1::BIGINT),
    ('Successful Dribbles', 'dribbles_successful', 1::BIGINT),
    ('Successful Crosses', 'crosses_successful', 1::BIGINT),
    ('Passes Opposition Half', 'passes_opposition_half', 1::BIGINT),
    ('Passes Own Half', 'passes_own_half', 1::BIGINT),
    ('Long Passes', 'long_passes', 1::BIGINT),
    ('Key Passes', 'key_passes', 1::BIGINT),
    ('Interceptions', 'interceptions', 1::BIGINT),
    ('Clearances', 'clearances', 1::BIGINT),
    ('Successful Aerial Duels', 'aerial_duels_successful', 1::BIGINT),
    ('Aerial Duels', 'aerial_duels', 1::BIGINT),
    ('Attacks', 'attacks', 1::BIGINT)
) AS seed(display_name, measure_code, value_scale)
