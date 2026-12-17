/* @bruin
name: share.gold.dim_team_side
type: duckdb.sql
tags: [publish]
depends:
  - gold.dim_team_side
@bruin */

{% if var.publish_share %}
{{ attach_dashboard_share() }}
CREATE OR REPLACE TABLE "{{ var.share_database | replace('"', '""') }}".gold.dim_team_side AS
SELECT * FROM {{ warehouse_gold_table("dim_team_side") }}
{% else %}
SELECT 1;
{% endif %}
