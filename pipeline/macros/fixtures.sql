{% macro stage_fixture_changes(asset, highlightly_table='') %}
BEGIN TRANSACTION;
CREATE SCHEMA IF NOT EXISTS silver;

{% if not full_refresh %}
CREATE TEMP TABLE {{ asset }}_empty (
    fixture_id BIGINT,
    _source VARCHAR,
    _ingested_at TIMESTAMP
);

-- query_table resolves the source at bind time. An empty relation makes the
-- first run select all bronze fixtures, without requiring a separate bootstrap.
SET VARIABLE {{ asset }}_previous = (
    SELECT CASE WHEN EXISTS (
        SELECT 1 FROM duckdb_tables()
        WHERE database_name = current_database()
          AND schema_name = 'silver'
          AND table_name = '{{ asset }}'
    ) THEN '"' || replace(current_database(), '"', '""') || '".silver.{{ asset }}'
    ELSE '{{ asset }}_empty' END
);
{% endif %}

CREATE TEMP TABLE {{ asset }}_affected AS
WITH bronze_fixtures AS (
    SELECT id AS fixture_id, 'sportmonks' AS _source, MAX(_ingested_at) AS _ingested_at
    FROM bronze.sportmonks__fixtures
    GROUP BY id
    {% if highlightly_table %}
    UNION ALL
    SELECT id, 'highlightly', MAX(_ingested_at)
    FROM bronze.{{ highlightly_table }}
    GROUP BY id
    {% endif %}
)
{% if not full_refresh %}
, previous_fixtures AS (
    SELECT fixture_id,
        {% if highlightly_table %}_source{% else %}'sportmonks' AS _source{% endif %},
        MAX(_ingested_at) AS _ingested_at
    FROM query_table(getvariable('{{ asset }}_previous'))
    GROUP BY 1, 2
)
SELECT fixture_id, _source
FROM bronze_fixtures b
FULL OUTER JOIN previous_fixtures p USING (fixture_id, _source)
WHERE b.fixture_id IS NULL
   OR p.fixture_id IS NULL
   OR b._ingested_at IS DISTINCT FROM p._ingested_at
{% else %}
SELECT fixture_id, _source FROM bronze_fixtures
{% endif %};

CREATE TEMP TABLE {{ asset }}_rows AS
{% endmacro %}

{% macro changed_fixture_ids(asset, provider) %}
SELECT fixture_id FROM {{ asset }}_affected WHERE _source = '{{ provider }}'
{% endmacro %}

{% macro replace_fixture_rows(asset, multiple_sources=false) %}
;
{% if full_refresh %}
CREATE OR REPLACE TABLE silver.{{ asset }} AS SELECT * FROM {{ asset }}_rows;
{% else %}
CREATE TABLE IF NOT EXISTS silver.{{ asset }} AS
SELECT * FROM {{ asset }}_rows WHERE false;

-- Use affected fixture keys from bronze, including fixtures with zero child rows.
DELETE FROM silver.{{ asset }} AS existing
USING {{ asset }}_affected AS affected
WHERE existing.fixture_id = affected.fixture_id
{% if multiple_sources %}
  AND existing._source = affected._source
{% endif %};

INSERT INTO silver.{{ asset }} BY NAME SELECT * FROM {{ asset }}_rows;
DROP TABLE {{ asset }}_empty;
RESET VARIABLE {{ asset }}_previous;
{% endif %}
DROP TABLE {{ asset }}_rows;
DROP TABLE {{ asset }}_affected;
COMMIT;
{% endmacro %}
