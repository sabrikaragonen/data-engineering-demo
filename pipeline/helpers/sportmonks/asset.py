from ..warehouse_connection import ingestion_connection, require_key
from .db import ensure_schema
from .engine import load_table


def ingest(table):
    with ingestion_connection() as (warehouse, live, full):
        con = warehouse.client
        ensure_schema(con, [table])
        if not live:
            return
        require_key("SPORTMONKS_API_KEY")
        con.execute("BEGIN TRANSACTION")
        try:
            load_table(con, table, "full" if full else "incremental")
            con.execute("COMMIT")
        except BaseException:
            con.execute("ROLLBACK")
            raise
