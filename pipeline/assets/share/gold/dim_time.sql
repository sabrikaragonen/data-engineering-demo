/* @bruin
name: share.gold.dim_time
type: duckdb.sql
tags: [publish]
depends:
  - meta.quality_checks
  - gold.dim_time
@bruin */

{% if var.publish_share %}
{{ attach_dashboard_share() }}
CREATE OR REPLACE TABLE "{{ var.share_database | replace('"', '""') }}".gold.dim_time AS
SELECT * FROM query_table(current_database() || '.gold.dim_time')
{% else %}
SELECT 1;
{% endif %}
