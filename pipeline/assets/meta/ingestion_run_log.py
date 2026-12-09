""" @bruin
name: meta.ingestion_run_log
image: python:3.12
secrets:
  - key: warehouse
@bruin """

import json
import logging
import os
import sys
from datetime import date, timedelta
from pathlib import Path

from bruin import get_connection
from dotenv import load_dotenv

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))

from pipeline.helpers.datascience import predict_match_outcomes as predictions
from pipeline.helpers.groq import generate_round_discussions as discussions
from pipeline.helpers.highlightly import db as highlightly_db, engine as highlightly
from pipeline.helpers.run_log import record_run
from pipeline.helpers.sportmonks import db as sportmonks_db, engine as sportmonks


def main():
    load_dotenv(ROOT / ".env")
    logging.basicConfig(level=logging.INFO)
    ingest = json.loads(os.environ["BRUIN_VARS"])["ingest"]
    if ingest:
        for key in ("SPORTMONKS_API_KEY", "HIGHLIGHTLY_API_KEY"):
            if not os.getenv(key):
                raise ValueError(f"Set {key} before running live ingestion")

    with get_connection("warehouse") as warehouse:
        if warehouse.type == "duckdb":
            warehouse.raw["path"] = str(ROOT / warehouse.raw["path"])
        con = warehouse.client
        sportmonks_db.ensure_schema(con)
        highlightly_db.ensure_schema(con)
        catalog = con.execute("SELECT current_database()").fetchone()[0]
        db = '"' + catalog.replace('"', '""') + '"'
        con.execute(discussions.BRONZE_CREATE_SQL.format(db=db))
        con.execute(predictions.BRONZE_CREATE_SQL.format(db=db))
        predictions.migrate_bronze(con, db)

        if not ingest:
            return

        full = os.getenv("BRUIN_FULL_REFRESH") == "1"
        mode = "full" if full else "incremental"
        with record_run(con, "sportmonks", mode):
            sportmonks.run(con, mode=mode)
        with record_run(con, "highlightly", mode):
            if full:
                highlightly.run(con, mode="full")
            else:
                today = date.today()
                highlightly.run(con, from_date=today - timedelta(days=7), to_date=today, overwrite=True)

        # The optional producers read the previous gold snapshot.
        has_gold = con.execute(
            "SELECT count(*) FROM information_schema.tables WHERE table_catalog = ? "
            "AND table_schema = 'gold' AND table_name = 'fct_team_matches'", [catalog],
        ).fetchone()[0]
        if warehouse.type == "motherduck" and has_gold:
            with record_run(con, "datascience", "incremental"):
                predictions.run(con, db, dry_run=False)
            if os.getenv("GROQ_API_KEY"):
                season = con.execute(
                    "SELECT season FROM gold.dim_date WHERE is_current_season ORDER BY date DESC LIMIT 1"
                ).fetchone()
                if season:
                    discussions.generate_discussions(con, db, season[0])


if __name__ == "__main__":
    main()
