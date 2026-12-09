/* @bruin
name: share.gold.dim_coach
type: duckdb.sql
tags: [publish]
depends:
  - meta.quality_checks
  - gold.dim_coach
@bruin */

{% if var.publish_share %}
{{ attach_dashboard_share() }}
CREATE OR REPLACE TABLE "{{ var.share_database | replace('"', '""') }}".gold.dim_coach AS
SELECT * FROM query_table(current_database() || '.gold.dim_coach')
{% else %}
SELECT 1;
{% endif %}
