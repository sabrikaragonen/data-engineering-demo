""" @bruin
name: bronze.sportmonks__stages
connection: warehouse
image: python:3.12
secrets:
  - key: warehouse
depends:
  - bronze.sportmonks__seasons
custom_checks:
- name: sportmonks__stages_freshness
  query: SELECT 1 FROM bronze.sportmonks__stages HAVING coalesce(max(_ingested_at) < current_timestamp - INTERVAL '49 hours',
    true)
  count: 0
@bruin """

from pipeline.helpers.sportmonks.engine import load_table, prepare_tables
from pipeline.helpers.warehouse_connection import ingestion_connection, require_key, transaction

ENDPOINT = {
    "table":       "sportmonks__stages",
    "path":        "/stages/seasons/{season_id}",
    "strategy":    "season_based",
    "delete":      "seasonal",
    "includes":    "league;season;type;rounds;currentRound;topscorers;statistics",
    # stage_map built here is consumed by stage_topscorers / stage_statistics below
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
