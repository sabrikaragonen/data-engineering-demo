/* @bruin
name: share.gold.dim_transfer_partner_team
type: duckdb.sql
tags: [publish]
depends:
  - meta.quality_checks
  - gold.dim_transfer_partner_team
@bruin */

{% if var.publish_share %}
{{ attach_dashboard_share() }}
CREATE OR REPLACE TABLE "{{ var.share_database | replace('"', '""') }}".gold.dim_transfer_partner_team AS
SELECT * FROM query_table(current_database() || '.gold.dim_transfer_partner_team')
{% else %}
SELECT 1;
{% endif %}
