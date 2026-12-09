""" @bruin
name: bronze.sportmonks__rounds
image: python:3.12
secrets:
  - key: warehouse
depends:
  - bronze.sportmonks__seasons
@bruin """

from pipeline.helpers.sportmonks.engine import load_table, prepare_tables
from pipeline.helpers.warehouse_connection import ingestion_connection, require_key, transaction

ENDPOINT = {
    "table":       "sportmonks__rounds",
    "path":        "/rounds/seasons/{season_id}",
    "strategy":    "season_based",
    "delete":      "seasonal",
    "includes":    "sport;league;season;stage;fixtures;statistics",
    "context_key": "round_map",
    "modes":       ["full", "incremental"],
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
