/* @bruin
name: share.gold.dim_stadium
type: duckdb.sql
tags: [publish]
depends:
  - meta.quality_checks
  - gold.dim_stadium
@bruin */

{% if var.publish_share %}
{{ attach_dashboard_share() }}
CREATE OR REPLACE TABLE "{{ var.share_database | replace('"', '""') }}".gold.dim_stadium AS
SELECT * FROM query_table(current_database() || '.gold.dim_stadium')
{% else %}
SELECT 1;
{% endif %}
