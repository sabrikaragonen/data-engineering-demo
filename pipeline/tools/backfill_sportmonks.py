"""
Sportmonks bronze ingestion entry point.

Usage
-----
  python -m pipeline.tools.backfill_sportmonks --mode full --db /path/to/local.duckdb
  python -m pipeline.tools.backfill_sportmonks --mode incremental --db md:superligaen
  python -m pipeline.tools.backfill_sportmonks                          # DUCKDB_PATH env var or config default
  python -m pipeline.tools.backfill_sportmonks --tables sportmonks__states,sportmonks__tv_stations
  python -m pipeline.tools.backfill_sportmonks --mode full --leagues 501                      # one league only
  python -m pipeline.tools.backfill_sportmonks --mode full --leagues 501 --seasons 2015/2016  # one season backfill

Note: --tables skips the seasons/teams bootstrap, so date_based and
season_based entries will produce 0 rows when run in isolation.

League/season scoping: deletes on league-tagged tables (league, seasons,
fixtures) are constrained to the scoped leagues, so other leagues' bronze
rows survive a scoped run.  Cross-league tables (players, transfers, rivals,
reference data) are always refreshed in full.  --seasons narrows which
seasons are iterated (use with --mode full); bronze season storage stays
complete regardless.

Modes
-----
Both modes load every table.  The difference is refresh granularity, driven by
each table’s delete strategy:

  full          Complete historical load from FIRST_SEASON_YEAR onwards.
                  global tables   → full truncate + reload
                  seasonal tables → all in-scope seasons deleted + reloaded
                  fixtures        → all season date ranges in 90-day chunks

  incremental   Daily refresh (default).
                  global tables   → full truncate + reload  (same as full)
                  seasonal tables → current season only deleted + reloaded
                  fixtures        → rolling window: last 7 days + next 60 days

Endpoint configuration lives in the individual Bruin asset files.
To add, remove, or adjust an endpoint — edit the manifest, not this file.
"""

import argparse
import logging
import json
from importlib import import_module
from pathlib import Path
import os
import sys

import duckdb
from dotenv import load_dotenv

load_dotenv(os.path.join(os.path.dirname(__file__), "..", "..", ".env"))

from pipeline.helpers.bronze_schema import insert_batch
from pipeline.helpers.sportmonks.config import DEFAULT_DB_PATH, FIRST_SEASON_YEAR, LEAGUE_IDS
from pipeline.helpers.sportmonks.engine import (
    _Context, _delete_scope, _dispatch, _rows, _season_context, prepare_tables,
)
from pipeline.helpers.warehouse_connection import transaction


logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] %(message)s",
    datefmt="%H:%M:%S",
)
log = logging.getLogger(__name__)


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Sportmonks football bronze ingestion",
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    parser.add_argument(
        "--mode",
        choices=["full", "incremental"],
        default="incremental",
        help="full = initial historical load; incremental = daily refresh (default)",
    )
    parser.add_argument(
        "--db",
        default=None,
        metavar="PATH_OR_URL",
        help=(
            "DuckDB file path or MotherDuck URL (e.g. md:superligaen). "
            "Falls back to DUCKDB_PATH env var, then config default."
        ),
    )
    parser.add_argument(
        "--tables",
        default=None,
        metavar="TABLE1,TABLE2",
        help="Comma-separated list of table names to run (default: all).",
    )
    parser.add_argument(
        "--leagues",
        default=None,
        metavar="ID1,ID2",
        help="Comma-separated league ids to scope the run to "
             "(default: all configured leagues).",
    )
    parser.add_argument(
        "--seasons",
        default=None,
        metavar="NAME1,NAME2",
        help='Comma-separated season names to iterate, e.g. "2015/2016" '
             "(default: all in scope). Intended for --mode full backfills.",
    )
    args = parser.parse_args()

    if "SPORTMONKS_API_KEY" not in os.environ:
        log.error("SPORTMONKS_API_KEY is not set — check your .env file")
        sys.exit(1)

    tables  = set(args.tables.split(",")) if args.tables else None
    leagues = [int(x) for x in args.leagues.split(",")] if args.leagues else None
    seasons = [s.strip() for s in args.seasons.split(",")] if args.seasons else None
    path = args.db or os.getenv("DUCKDB_PATH", DEFAULT_DB_PATH)
    with duckdb.connect(path) as conn:
        prepare_tables(conn, list(endpoint_manifest()))
        run(conn, mode=args.mode, tables=tables, leagues=leagues, seasons=seasons)


# Order for standalone provider backfills. Each endpoint is defined in its asset.
ASSET_NAMES = (
    "sportmonks__core_continents",
    "sportmonks__core_countries",
    "sportmonks__core_regions",
    "sportmonks__types",
    "sportmonks__states",
    "sportmonks__tv_stations",
    "sportmonks__league",
    "sportmonks__seasons",
    "sportmonks__stages",
    "sportmonks__rounds",
    "sportmonks__teams",
    "sportmonks__venues",
    "sportmonks__referees",
    "sportmonks__standings",
    "sportmonks__topscorers",
    "sportmonks__stage_topscorers",
    "sportmonks__stage_statistics",
    "sportmonks__round_statistics",
    "sportmonks__rivals",
    "sportmonks__transfers",
    "sportmonks__fixtures",
)


def endpoint_manifest():
    for name in ASSET_NAMES:
        if name == "sportmonks__seasons":
            # Manual backfills derive the same season rows from the stored league JSON.
            yield {
                "table": name,
                "path": "",
                "strategy": "seasons_from_league",
                "delete": "global",
                "includes": "",
                "modes": ["full", "incremental"],
            }
        else:
            asset = import_module(f"pipeline.assets.bronze.{name}")
            if name == "sportmonks__transfers":
                yield asset.FULL_ENDPOINT
                yield asset.INCREMENTAL_ENDPOINT
            else:
                yield asset.ENDPOINT


def _handle_seasons_from_league(conn, entry: dict, ctx: _Context):
    """Derive the season catalog from the raw league payload during manual backfills."""
    payloads = {}
    for league_id in ctx.league_scope:
        result = conn.execute(
            "SELECT raw_json FROM bronze.sportmonks__league WHERE _league_id = ?",
            [league_id],
        ).fetchone()
        if not result:
            raise ValueError(f"No Sportmonks league payload for {league_id}; run the league loader first")
        payloads[league_id] = json.loads(result[0])["seasons"]

    _delete_scope(conn, entry["table"], league_ids=ctx.league_delete_scope())
    for league_id, raw in payloads.items():
        seasons = sorted(
            (season for season in raw if int(season["name"][:4]) >= FIRST_SEASON_YEAR),
            key=lambda season: season["starting_at"],
        )
        insert_batch(conn, entry["table"], _rows(seasons, league_id=league_id))
        _season_context(ctx, league_id, seasons)
        log.info("League %d: %d seasons written", league_id, len(seasons))
    ctx.all_seasons.sort(key=lambda season: season["starting_at"])


# ── Public entry points ────────────────────────────────────────────────────────

_VALID_STRATEGIES = {
    "static", "seasons_from_league", "season_based", "stage_based",
    "round_based", "team_based", "pair_based", "date_based",
}
_REQUIRED_KEYS = {"table", "path", "strategy", "delete", "includes"}

def _validate_manifest(entries) -> None:
    errors = []
    for i, entry in enumerate(entries):
        missing = _REQUIRED_KEYS - entry.keys()
        if missing:
            errors.append(f"entry[{i}] ({entry.get('table', '?')}): missing keys {missing}")
        if entry.get("strategy") not in _VALID_STRATEGIES:
            errors.append(f"entry[{i}] ({entry.get('table', '?')}): unknown strategy {entry.get('strategy')!r}")
    if errors:
        raise ValueError("ENDPOINT_MANIFEST validation failed:\n" + "\n".join(errors))


def run(conn, mode: str = "incremental", tables: set = None,
        leagues: list = None, seasons: list = None) -> None:
    """
    Execute the ingestion pipeline driven by ENDPOINT_MANIFEST.

    mode "full"        — all seasons iterated for seasonal tables;
                         full season-range chunks for fixtures
    mode "incremental" — current season only for seasonal tables;
                         rolling -7 / +60 day window for fixtures
    tables             — optional set of table names to restrict the run to;
                         if None, all manifest entries for the given mode are run
    leagues            — optional list of league ids to scope the run to (must
                         be a subset of LEAGUE_IDS).  Deletes on league-tagged
                         tables are then league-scoped; cross-league tables
                         (players, transfers, rivals, reference data) are still
                         refreshed in full.
    seasons            — optional list of season names (e.g. "2015/2016") to
                         restrict seasonal / fixture iteration to.  Intended
                         for --mode full backfills; bronze season storage stays
                         complete regardless.
    """
    if mode not in ("full", "incremental"):
        raise ValueError(f"mode must be 'full' or 'incremental', got {mode!r}")
    if leagues:
        unknown = set(leagues) - set(LEAGUE_IDS)
        if unknown:
            raise ValueError(f"unknown league ids {sorted(unknown)} — "
                             f"configured leagues: {LEAGUE_IDS}")

    entries = list(endpoint_manifest())
    _validate_manifest(entries)
    log.info("=== %s LOAD START ===", mode.upper())
    if leagues:
        log.info("league scope: %s", leagues)
    if seasons:
        log.info("season scope: %s", seasons)

    ctx = _Context(leagues=leagues, seasons=seasons)
    active = [e for e in entries if mode in e.get("modes", ["full"])]
    if tables:
        active = [e for e in active if e["table"] in tables]

    for entry in active:
        try:
            with transaction(conn):
                if entry["strategy"] == "seasons_from_league":
                    _handle_seasons_from_league(conn, entry, ctx)
                else:
                    _dispatch(conn, entry, ctx, mode)
        except Exception as exc:
            log.error("FAILED  %s  (%s): %s", entry["table"], entry["strategy"], exc)
            raise

    log.info("=== %s LOAD COMPLETE ===", mode.upper())


if __name__ == "__main__":
    main()
