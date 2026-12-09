/* @bruin
name: share.gold.fct_match_events
type: duckdb.sql
tags: [publish]
depends:
  - meta.quality_checks
  - gold.fct_match_events
@bruin */

{% if var.publish_share %}
{{ attach_dashboard_share() }}
CREATE OR REPLACE TABLE "{{ var.share_database | replace('"', '""') }}".gold.fct_match_events AS
SELECT * FROM query_table(current_database() || '.gold.fct_match_events')
{% else %}
SELECT 1;
{% endif %}
