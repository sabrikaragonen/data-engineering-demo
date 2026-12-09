/* @bruin
name: share.gold.dim_position
type: duckdb.sql
tags: [publish]
depends:
  - meta.quality_checks
  - gold.dim_position
@bruin */

{% if var.publish_share %}
{{ attach_dashboard_share() }}
CREATE OR REPLACE TABLE "{{ var.share_database | replace('"', '""') }}".gold.dim_position AS
SELECT * FROM query_table(current_database() || '.gold.dim_position')
{% else %}
SELECT 1;
{% endif %}
