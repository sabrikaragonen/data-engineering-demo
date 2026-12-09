from ..warehouse_connection import ingestion_connection, require_key
from .engine import load_table, prepare_tables


def ingest(endpoints):
    with ingestion_connection() as (warehouse, live, full):
        con = warehouse.client
        prepare_tables(con, endpoints)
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


def materialize_reference(endpoint):
    import json
    from datetime import datetime, timezone

    import pyarrow as pa

    from .api import endpoint_params, get_paginated
    from .config import API_BASE

    with ingestion_connection() as (warehouse, live, _):
        if live:
            require_key("SPORTMONKS_API_KEY")
            records = get_paginated(endpoint["path"], endpoint_params(endpoint), endpoint.get("base", API_BASE))
        else:
            exists = warehouse.client.execute(
                "SELECT 1 FROM information_schema.tables "
                "WHERE table_catalog = current_database() AND table_schema = 'bronze' AND table_name = ?",
                [endpoint["table"]],
            ).fetchone()
            if exists:
                return None
            records = []

    loaded_at = datetime.now(timezone.utc).replace(tzinfo=None)
    size = len(records)
    return pa.table({
        "id": pa.array([record["id"] for record in records], type=pa.int64()),
        "raw_json": pa.array([json.dumps(record) for record in records], type=pa.string()),
        "_season_id": pa.nulls(size, pa.int32()),
        "_fixture_date": pa.nulls(size, pa.date32()),
        "_league_id": pa.nulls(size, pa.int32()),
        "_ingested_at": pa.array([loaded_at] * size, type=pa.timestamp("us")),
    })
