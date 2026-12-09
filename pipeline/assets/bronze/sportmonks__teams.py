""" @bruin
name: bronze.sportmonks__teams
image: python:3.12
secrets:
  - key: warehouse
depends:
  - bronze.sportmonks__seasons
@bruin """

from pipeline.helpers.sportmonks.engine import load_table, prepare_tables
from pipeline.helpers.warehouse_connection import ingestion_connection, require_key, transaction

ENDPOINT = {
    "table":       "sportmonks__teams",
    "path":        "/teams/seasons/{season_id}",
    "strategy":    "season_based",
    "delete":      "seasonal",
    "includes":    "sport;country;venue;coaches;rivals;activeSeasons;statistics",
    # team_map built here drives rivals below and populates ctx.all_team_ids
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
