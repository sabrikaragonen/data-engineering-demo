/* @bruin
name: share.gold.dim_match_result
type: duckdb.sql
tags: [publish]
depends:
  - meta.quality_checks
  - gold.dim_match_result
@bruin */

{% if var.publish_share %}
{{ attach_dashboard_share() }}
CREATE OR REPLACE TABLE "{{ var.share_database | replace('"', '""') }}".gold.dim_match_result AS
SELECT * FROM query_table(current_database() || '.gold.dim_match_result')
{% else %}
SELECT 1;
{% endif %}
