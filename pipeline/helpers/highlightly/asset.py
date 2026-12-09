from datetime import date, timedelta

from ..bronze_schema import ensure_bronze_tables
from ..warehouse_connection import ingestion_connection, require_key
from .engine import run


def ingest(table):
    with ingestion_connection() as (warehouse, live, full):
        con = warehouse.client
        ensure_bronze_tables(con, [table])
        if not live:
            return
        require_key("HIGHLIGHTLY_API_KEY")
        if full:
            run(con, mode="full", table=table)
        else:
            today = date.today()
            run(con, from_date=today - timedelta(days=7), to_date=today, overwrite=True, table=table)
