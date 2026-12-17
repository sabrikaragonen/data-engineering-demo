/* @bruin
name: share.gold.dashboard_refresh
type: duckdb.sql
tags: [publish]
depends:
  - share.gold.dim_appearance_type
  - share.gold.dim_coach
  - share.gold.dim_date
  - share.gold.dim_formation
  - share.gold.dim_league
  - share.gold.dim_match
  - share.gold.dim_match_event_type
  - share.gold.dim_match_minute
  - share.gold.dim_match_result
  - share.gold.dim_opponent_team
  - share.gold.dim_persona
  - share.gold.dim_player
  - share.gold.dim_position
  - share.gold.dim_referee
  - share.gold.dim_stadium
  - share.gold.dim_team
  - share.gold.dim_team_side
  - share.gold.dim_time
  - share.gold.dim_transfer_partner_team
  - share.gold.dim_transfer_status
  - share.gold.dim_transfer_type
  - share.gold.fct_match_discussions
  - share.gold.fct_match_events
  - share.gold.fct_match_predictions
  - share.gold.fct_player_appearances
  - share.gold.fct_team_matches
  - share.gold.fct_team_transfers
@bruin */

{% if var.publish_share %}
{{ attach_dashboard_share() }}
CREATE OR REPLACE TABLE "{{ var.share_database | replace('"', '""') }}".gold.dashboard_refresh AS
SELECT current_timestamp AT TIME ZONE 'UTC' AS published_at_utc;
{% else %}
SELECT 1;
{% endif %}
