import json
from datetime import datetime, timezone


def ensure_bronze_tables(conn, tables):
    conn.execute("CREATE SCHEMA IF NOT EXISTS bronze")
    for table in tables:
        conn.execute(f"""
            CREATE TABLE IF NOT EXISTS bronze.{table} (
                id            BIGINT,
                raw_json      JSON      NOT NULL,
                _season_id    INTEGER,
                _fixture_date DATE,
                _league_id    INTEGER,
                _ingested_at  TIMESTAMP DEFAULT current_timestamp
            )
        """)


_INSERT_CHUNK = 2000  # rows per INSERT statement; keeps parameter count well under DuckDB's 65535 limit (2000×6=12000)


def insert_batch(
    conn,
    table: str,
    rows: list,  # list of (id, raw_json_str, season_id, fixture_date, league_id)
) -> None:
    if not rows:
        return
    now = datetime.now(timezone.utc)
    rows_with_ts = [(*r, now) for r in rows]
    # Single multi-row INSERT per chunk instead of executemany (one round trip per row).
    # Reduces MotherDuck latency from O(n) network round trips to O(n/chunk).
    for i in range(0, len(rows_with_ts), _INSERT_CHUNK):
        chunk = rows_with_ts[i : i + _INSERT_CHUNK]
        placeholders = ",".join(["(?,?,?,?,?,?)"] * len(chunk))
        flat = [v for row in chunk for v in row]
        conn.execute(
            f"INSERT INTO bronze.{table} "
            f"(id, raw_json, _season_id, _fixture_date, _league_id, _ingested_at) "
            f"VALUES {placeholders}",
            flat,
        )



def raw_json_rows(records):
    return bronze_arrow_table([(record["id"], record, None, None, None) for record in records])


def bronze_arrow_table(rows):
    """Encode provider payloads for native Bruin materialization."""
    import pyarrow as pa

    loaded_at = datetime.now(timezone.utc).replace(tzinfo=None)
    return pa.table({
        "id": pa.array([row[0] for row in rows], type=pa.int64()),
        "raw_json": pa.array([json.dumps(row[1]) for row in rows], type=pa.string()),
        "_season_id": pa.array([row[2] for row in rows], type=pa.int32()),
        "_fixture_date": pa.array([row[3] for row in rows], type=pa.date32()),
        "_league_id": pa.array([row[4] for row in rows], type=pa.int32()),
        "_ingested_at": pa.array([loaded_at] * len(rows), type=pa.timestamp("us")),
    })
