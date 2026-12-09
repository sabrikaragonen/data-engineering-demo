/* @bruin
name: share.gold.dim_team_side
type: duckdb.sql
tags: [publish]
depends:
  - meta.quality_checks
  - gold.dim_team_side
@bruin */

{% if var.publish_share %}
{{ attach_dashboard_share() }}
CREATE OR REPLACE TABLE "{{ var.share_database | replace('"', '""') }}".gold.dim_team_side AS
SELECT * FROM query_table(current_database() || '.gold.dim_team_side')
{% else %}
SELECT 1;
{% endif %}
