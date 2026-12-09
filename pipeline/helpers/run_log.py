from contextlib import contextmanager
from datetime import datetime, timezone


@contextmanager
def record_run(con, producer, mode):
    started = datetime.now(timezone.utc).replace(tzinfo=None)
    status, error = "success", None
    try:
        yield
    except Exception as exc:
        status, error = "failure", str(exc)
        raise
    finally:
        con.execute(
            "INSERT INTO meta.ingestion_run_log VALUES (?, ?, ?, ?, ?, ?)",
            [producer, mode, status, started, datetime.now(timezone.utc).replace(tzinfo=None), error],
        )
