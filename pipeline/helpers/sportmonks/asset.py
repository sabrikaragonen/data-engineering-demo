from ..warehouse_connection import ingestion_connection, require_key
from .db import ensure_schema
from .engine import load_table


def ingest(endpoints):
    with ingestion_connection() as (warehouse, live, full):
        con = warehouse.client
        ensure_schema(con, endpoints)
        if not live:
            return
        require_key("SPORTMONKS_API_KEY")
        con.execute("BEGIN TRANSACTION")
        try:
            mode = "full" if full else "incremental"
            entry = next(entry for entry in endpoints if mode in entry["modes"])
            load_table(con, entry, mode)
            con.execute("COMMIT")
        except BaseException:
            con.execute("ROLLBACK")
            raise
