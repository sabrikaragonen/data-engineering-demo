/* @bruin
name: share.gold.dim_player
type: duckdb.sql
tags: [publish]
depends:
  - meta.quality_checks
  - gold.dim_player
@bruin */

{% if var.publish_share %}
{{ attach_dashboard_share() }}
CREATE OR REPLACE TABLE "{{ var.share_database | replace('"', '""') }}".gold.dim_player AS
SELECT * FROM query_table(current_database() || '.gold.dim_player')
{% else %}
SELECT 1;
{% endif %}
