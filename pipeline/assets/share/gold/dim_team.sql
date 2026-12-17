/* @bruin
name: share.gold.dim_team
type: duckdb.sql
tags: [publish]
depends:
  - gold.dim_team
@bruin */

{% if var.publish_share %}
{{ attach_dashboard_share() }}
CREATE OR REPLACE TABLE "{{ var.share_database | replace('"', '""') }}".gold.dim_team AS
SELECT * FROM {{ warehouse_gold_table("dim_team") }}
{% else %}
SELECT 1;
{% endif %}
