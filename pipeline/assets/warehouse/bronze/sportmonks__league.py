""" @bruin
name: bronze.sportmonks__league
connection: warehouse
image: python:3.12
secrets:
  - key: warehouse
custom_checks:
- name: sportmonks__league_freshness
  query: SELECT 1 FROM bronze.sportmonks__league HAVING coalesce(max(_ingested_at) < current_timestamp - INTERVAL '49 hours',
    true)
  count: 0
@bruin """

from pipeline.helpers.sportmonks.engine import load_table, prepare_tables
from pipeline.helpers.warehouse_connection import ingestion_connection, require_key, transaction

ENDPOINT = {
    "table":    "sportmonks__league",
    # {league_id} → engine loops over LEAGUE_IDS, one call per league
    "path":     "/leagues/{league_id}",
    "strategy": "static",
    "delete":   "global",
    "includes": "sport;country;stages;currentSeason;seasons",
}


def main():
    with ingestion_connection() as (warehouse, live, _):
        conn = warehouse.client
        prepare_tables(conn, (ENDPOINT,))
        if live:
            require_key("SPORTMONKS_API_KEY")
            with transaction(conn):
                load_table(conn, ENDPOINT)


if __name__ == "__main__":
    main()
