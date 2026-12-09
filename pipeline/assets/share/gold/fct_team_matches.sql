/* @bruin
name: share.gold.fct_team_matches
type: duckdb.sql
tags: [publish]
depends:
  - meta.quality_checks
  - gold.fct_team_matches
@bruin */

{% if var.publish_share %}
{{ attach_dashboard_share() }}
CREATE OR REPLACE TABLE "{{ var.share_database | replace('"', '""') }}".gold.fct_team_matches AS
SELECT * FROM query_table(current_database() || '.gold.fct_team_matches')
{% else %}
SELECT 1;
{% endif %}
