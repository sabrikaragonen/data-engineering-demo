/* @bruin
name: share.gold.dim_league
type: duckdb.sql
tags: [publish]
depends:
  - gold.dim_league
@bruin */

{% if var.publish_share %}
{{ attach_dashboard_share() }}
CREATE OR REPLACE TABLE "{{ var.share_database | replace('"', '""') }}".gold.dim_league AS
SELECT * FROM {{ warehouse_gold_table("dim_league") }}
{% else %}
SELECT 1;
{% endif %}
