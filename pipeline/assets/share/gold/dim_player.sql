/* @bruin
name: share.gold.dim_player
type: duckdb.sql
tags: [publish]
depends:
  - gold.dim_player
@bruin */

{% if var.publish_share %}
{{ attach_dashboard_share() }}
CREATE OR REPLACE TABLE "{{ var.share_database | replace('"', '""') }}".gold.dim_player AS
SELECT * FROM {{ warehouse_gold_table("dim_player") }}
{% else %}
SELECT 1;
{% endif %}
