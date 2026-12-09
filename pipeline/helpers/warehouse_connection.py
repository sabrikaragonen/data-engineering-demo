import json
import logging
import os
from contextlib import contextmanager
from datetime import date
from pathlib import Path

from bruin import get_connection
from dotenv import load_dotenv

ROOT = Path(__file__).resolve().parents[2]


@contextmanager
def ingestion_connection():
    load_dotenv(ROOT / ".env")
    logging.basicConfig(level=logging.INFO)
    live = json.loads(os.environ["BRUIN_VARS"])["ingest"]
    full = os.getenv("BRUIN_FULL_REFRESH") == "1"
    with get_connection("warehouse") as warehouse:
        if warehouse.type == "duckdb":
            warehouse.raw["path"] = str(ROOT / warehouse.raw["path"])
        yield warehouse, live, full


def require_key(name):
    if not os.getenv(name):
        raise ValueError(f"Set {name} before running live ingestion")


def current_database(con):
    name = con.execute("SELECT current_database()").fetchone()[0]
    return '"' + name.replace('"', '""') + '"'



def table_exists(con, schema, table):
    return con.execute(
        "SELECT 1 FROM information_schema.tables "
        "WHERE table_catalog = current_database() AND table_schema = ? AND table_name = ?",
        [schema, table],
    ).fetchone() is not None


@contextmanager
def transaction(con):
    con.execute("BEGIN TRANSACTION")
    try:
        yield
        con.execute("COMMIT")
    except BaseException:
        con.execute("ROLLBACK")
        raise



def run_dates():
    return date.fromisoformat(os.environ["BRUIN_START_DATE"]), date.fromisoformat(os.environ["BRUIN_END_DATE"])
