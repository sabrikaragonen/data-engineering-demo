/* @bruin
name: share.gold.dim_league
type: duckdb.sql
tags: [publish]
depends:
  - meta.quality_checks
  - gold.dim_league
@bruin */

{% if var.publish_share %}
{{ attach_dashboard_share() }}
CREATE OR REPLACE TABLE "{{ var.share_database | replace('"', '""') }}".gold.dim_league AS
SELECT * FROM query_table(current_database() || '.gold.dim_league')
{% else %}
SELECT 1;
{% endif %}
