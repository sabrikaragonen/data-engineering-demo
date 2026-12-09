/* @bruin
name: share.gold.fct_team_transfers
type: duckdb.sql
tags: [publish]
depends:
  - meta.quality_checks
  - gold.fct_team_transfers
@bruin */

{% if var.publish_share %}
{{ attach_dashboard_share() }}
CREATE OR REPLACE TABLE "{{ var.share_database | replace('"', '""') }}".gold.fct_team_transfers AS
SELECT * FROM query_table(current_database() || '.gold.fct_team_transfers')
{% else %}
SELECT 1;
{% endif %}
