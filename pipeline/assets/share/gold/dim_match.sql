/* @bruin
name: share.gold.dim_match
type: duckdb.sql
tags: [publish]
depends:
  - meta.quality_checks
  - gold.dim_match
@bruin */

{% if var.publish_share %}
{{ attach_dashboard_share() }}
CREATE OR REPLACE TABLE "{{ var.share_database | replace('"', '""') }}".gold.dim_match AS
SELECT * FROM query_table(current_database() || '.gold.dim_match')
{% else %}
SELECT 1;
{% endif %}
