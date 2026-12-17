{% macro attach_dashboard_share() %}
SELECT CASE
    WHEN NOT regexp_full_match('{{ var.share_database | replace("'", "''") }}', '[A-Za-z_][A-Za-z0-9_]*')
        THEN error('Share database must be a SQL identifier')
    WHEN lower(current_database()) = lower('{{ var.share_database | replace("'", "''") }}')
        THEN error('Choose a database separate from the active warehouse')
END;

{% if var.share_storage == "duckdb" %}
ATTACH IF NOT EXISTS './{{ var.share_database | replace("'", "''") }}.duckdb' AS "{{ var.share_database | replace('"', '""') }}";
{% else %}
CREATE DATABASE IF NOT EXISTS "{{ var.share_database | replace('"', '""') }}";
ATTACH IF NOT EXISTS 'md:{{ var.share_database | replace("'", "''") }}';
{% endif %}

CREATE SCHEMA IF NOT EXISTS "{{ var.share_database | replace('"', '""') }}".gold;
{% endmacro %}

{% macro warehouse_gold_table(table_name) -%}
query_table('"' || replace(current_database(), '"', '""') || '".gold.{{ table_name }}')
{%- endmacro %}
