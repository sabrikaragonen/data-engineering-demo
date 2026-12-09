""" @bruin
name: bronze.ingest
image: python:3.12
secrets:
  - key: warehouse
    inject_as: FOOTBALL_WAREHOUSE
@bruin """

import json
import os
from pathlib import Path
import re
import subprocess
import sys

import duckdb
from dotenv import load_dotenv

BRONZE = Path(__file__).resolve().parent
ROOT = BRONZE.parents[1]
sys.path.insert(0, str(ROOT))

from assets.bronze.datascience.predict_match_outcomes import BRONZE_CREATE_SQL as PREDICTIONS_DDL, migrate_bronze
from assets.bronze.groq.generate_round_discussions import BRONZE_CREATE_SQL as DISCUSSIONS_DDL


def run_script(script, *args):
    subprocess.run([sys.executable, str(BRONZE / script), *args], cwd=ROOT, check=True)


def main():
    load_dotenv(ROOT / ".env")
    connection = json.loads(os.environ["FOOTBALL_WAREHOUSE"])
    ingest = json.loads(os.environ["BRUIN_VARS"])["ingest"]
    if connection.get("token"):
        database = connection["database"]
        if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", database):
            raise ValueError("Use a simple SQL identifier as the MotherDuck database name")
        os.environ["MOTHERDUCK_TOKEN"] = connection["token"]
        path = f"md:{database}"
    else:
        database = None
        path = str(ROOT / connection["path"])

    if ingest:
        for key in ("SPORTMONKS_API_KEY", "HIGHLIGHTLY_API_KEY"):
            if not os.getenv(key):
                raise ValueError(f"Set {key} before running live ingestion")

    # Reuse the providers' schema setup in isolated processes. Their modules
    # have local imports with overlapping names (db.py, config.py).
    for provider in ("sportmonks", "highlightly"):
        folder = BRONZE / provider
        subprocess.run(
            [sys.executable, "-c", "import sys; from db import connect, ensure_schema; "
             "with_db = connect(sys.argv[1]); ensure_schema(with_db); with_db.close()", path],
            cwd=folder, check=True,
        )

    with duckdb.connect(path) as con:
        catalog = con.execute("SELECT current_database()").fetchone()[0]
        quoted = '"' + catalog.replace('"', '""') + '"'
        con.execute(DISCUSSIONS_DDL.format(db=quoted))
        con.execute(PREDICTIONS_DDL.format(db=quoted))
        migrate_bronze(con, quoted)
        has_gold = con.execute(
            "SELECT count(*) FROM information_schema.tables WHERE table_catalog = ? "
            "AND table_schema = 'gold' AND table_name = 'fct_team_matches'", [catalog],
        ).fetchone()[0]

    if not ingest:
        return

    full = os.getenv("BRUIN_FULL_REFRESH") == "1"
    run_script("sportmonks/run.py", "--db", path, "--mode", "full" if full else "incremental")
    highlightly_scope = ["--mode", "full"] if full else ["--days-back", "7", "--overwrite"]
    run_script("highlightly/run.py", "--db", path, *highlightly_scope)

    # Producers read the previous gold snapshot, when available.
    if database and has_gold:
        run_script("datascience/predict_match_outcomes.py", "--db", database)
        if os.getenv("GROQ_API_KEY"):
            with duckdb.connect(path) as con:
                season = con.execute(
                    "SELECT season FROM gold.dim_date WHERE is_current_season ORDER BY date DESC LIMIT 1"
                ).fetchone()
            if season:
                run_script("groq/generate_round_discussions.py", "--db", database, "--season", season[0])


if __name__ == "__main__":
    main()
