/* @bruin
name: silver.referee_name_aliases
type: duckdb.sql
materialization:
  type: table
@bruin */

SELECT * FROM (VALUES
    ('García, Katia', 'Garcia, Katia', 'diacritic drift on the same Liga MX referee')
) AS seed(alias_name, canonical_name, note)
