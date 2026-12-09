""" @bruin
name: bronze.sportmonks__league
image: python:3.12
secrets:
  - key: warehouse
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
    "modes":    ["full", "incremental"],
}


def main():
    with ingestion_connection() as (warehouse, live, full):
        conn = warehouse.client
        prepare_tables(conn, (ENDPOINT,))
        if live:
            require_key("SPORTMONKS_API_KEY")
            with transaction(conn):
                load_table(conn, ENDPOINT, "full" if full else "incremental")


if __name__ == "__main__":
    main()
