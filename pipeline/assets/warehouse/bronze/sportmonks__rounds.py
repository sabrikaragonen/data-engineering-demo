""" @bruin
name: bronze.sportmonks__rounds
connection: warehouse
image: python:3.12
secrets:
  - key: warehouse
depends:
  - bronze.sportmonks__seasons
custom_checks:
- name: sportmonks__rounds_freshness
  query: SELECT 1 FROM bronze.sportmonks__rounds HAVING coalesce(max(_ingested_at) < current_timestamp - INTERVAL '49 hours',
    true)
  count: 0
@bruin """

from pipeline.helpers.sportmonks.engine import load_table, prepare_tables
from pipeline.helpers.warehouse_connection import ingestion_connection, require_key, transaction

ENDPOINT = {
    "table":       "sportmonks__rounds",
    "path":        "/rounds/seasons/{season_id}",
    "strategy":    "season_based",
    "delete":      "seasonal",
    "includes":    "sport;league;season;stage;fixtures;statistics",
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
