/* @bruin
name: share.gold.dim_formation
type: duckdb.sql
tags: [publish]
depends:
  - meta.quality_checks
  - gold.dim_formation
@bruin */

{% if var.publish_share %}
{{ attach_dashboard_share() }}
CREATE OR REPLACE TABLE "{{ var.share_database | replace('"', '""') }}".gold.dim_formation AS
SELECT * FROM query_table(current_database() || '.gold.dim_formation')
{% else %}
SELECT 1;
{% endif %}
