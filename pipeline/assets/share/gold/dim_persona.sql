/* @bruin
name: share.gold.dim_persona
type: duckdb.sql
tags: [publish]
depends:
  - meta.quality_checks
  - gold.dim_persona
@bruin */

{% if var.publish_share %}
{{ attach_dashboard_share() }}
CREATE OR REPLACE TABLE "{{ var.share_database | replace('"', '""') }}".gold.dim_persona AS
SELECT * FROM query_table(current_database() || '.gold.dim_persona')
{% else %}
SELECT 1;
{% endif %}
