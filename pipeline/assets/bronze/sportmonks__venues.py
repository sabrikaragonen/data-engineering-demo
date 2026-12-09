""" @bruin
name: bronze.sportmonks__venues
image: python:3.12
secrets:
  - key: warehouse
depends:
  - bronze.sportmonks__seasons
@bruin """

from pipeline.helpers.sportmonks.engine import load_table, prepare_tables
from pipeline.helpers.warehouse_connection import ingestion_connection, require_key, transaction

ENDPOINT = {
    "table":    "sportmonks__venues",
    "path":     "/venues/seasons/{season_id}",
    "strategy": "season_based",
    "delete":   "seasonal",
    "includes": "country;city",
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
