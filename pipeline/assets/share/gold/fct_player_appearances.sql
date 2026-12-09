/* @bruin
name: share.gold.fct_player_appearances
type: duckdb.sql
tags: [publish]
depends:
  - meta.quality_checks
  - gold.fct_player_appearances
@bruin */

{% if var.publish_share %}
{{ attach_dashboard_share() }}
CREATE OR REPLACE TABLE "{{ var.share_database | replace('"', '""') }}".gold.fct_player_appearances AS
SELECT * FROM query_table(current_database() || '.gold.fct_player_appearances')
{% else %}
SELECT 1;
{% endif %}
