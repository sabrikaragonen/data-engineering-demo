/* @bruin
name: share.gold.dim_referee
type: duckdb.sql
tags: [publish]
depends:
  - meta.quality_checks
  - gold.dim_referee
@bruin */

{% if var.publish_share %}
{{ attach_dashboard_share() }}
CREATE OR REPLACE TABLE "{{ var.share_database | replace('"', '""') }}".gold.dim_referee AS
SELECT * FROM query_table(current_database() || '.gold.dim_referee')
{% else %}
SELECT 1;
{% endif %}
