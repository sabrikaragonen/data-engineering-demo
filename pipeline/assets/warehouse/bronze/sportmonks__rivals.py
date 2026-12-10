""" @bruin
name: bronze.sportmonks__rivals
connection: warehouse
image: python:3.12
secrets:
  - key: warehouse
depends:
  - bronze.sportmonks__teams
custom_checks:
- name: sportmonks__rivals_freshness
  query: SELECT 1 FROM bronze.sportmonks__rivals HAVING coalesce(max(_ingested_at) < current_timestamp - INTERVAL '49 hours',
    true)
  count: 0
@bruin """

from pipeline.helpers.sportmonks.engine import load_table, prepare_tables
from pipeline.helpers.warehouse_connection import ingestion_connection, require_key, transaction

ENDPOINT = {
    "table":    "sportmonks__rivals",
    "path":     "/rivals/teams/{team_id}",
    "strategy": "team_based",
    "delete":   "global",
    "includes": "team;rival",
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
