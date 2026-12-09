"""
Highlightly bronze ingestion entry point (see config.LEAGUES for the roster).

Usage
-----
  python run.py --days-back 7                                 # rolling window
  python run.py --from-date 2024-07-01 --to-date 2024-12-31   # seed a window
  python run.py --seasons 2024                                # a whole season
  python run.py --leagues 119924                              # one league only
  python run.py --details-limit 20                            # cap detail calls
  python run.py --db md:superligaen                           # target MotherDuck

Scoping
-------
A run does two passes: refresh the season lists it touches (cheap, 4 calls per
season, and it keeps scheduled fixtures/scores current), then fetch missing
match details (one call per finished match — the expensive part).

  --leagues               league ids to run; default is every league in
                          config.LEAGUES.
  --from-date/--to-date   window for the detail pass; also decides which
                          seasons get re-listed. A window spanning June covers
                          two Highlightly seasons and both are handled.
  --days-back N           shorthand for a window ending today.
  --seasons               explicit season scope, overriding the window.
                          first_season is 2020 (all usable history; xG only
                          from 2024 — see config.py for the depth cliff).
  --overwrite             refetch details that already exist, replacing the
                          stored rows. Requires a window or --seasons: an
                          unscoped overwrite would refetch the same newest
                          matches every run and never progress. The nightly
                          job passes it with its rolling window so
                          late-arriving stat corrections always converge.
  (none of the above)     details are fetched newest-first across all seasons
                          in scope, so the freshest football lands first.

Budget
------
The free plan allows 100 requests/day, shared across every league on the key.
The client reads the remaining quota from every response and stops cleanly
when it runs out, so a large window is safe to ask for: it fetches what it
can — leagues interleaved fairly — and the next run resumes. Nothing stores a
cursor: the outstanding work is derived from the data (finished matches with
no detail row). A paid key reports its larger quota through the same header,
so a one-shot historical backfill needs no code change.
"""

import argparse
import logging
import os
import sys
from datetime import date, datetime, timedelta, timezone

from dotenv import load_dotenv

load_dotenv(os.path.join(os.path.dirname(__file__), "..", "..", "..", ".env"))

import engine
from config import LEAGUES
from db import connect, ensure_schema

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] %(message)s",
    datefmt="%H:%M:%S",
)
log = logging.getLogger(__name__)


def _parse_date(value: str, flag: str) -> date:
    try:
        return datetime.strptime(value, "%Y-%m-%d").date()
    except ValueError:
        log.error("%s must be YYYY-MM-DD, got %r", flag, value)
        sys.exit(2)


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Highlightly bronze ingestion",
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    parser.add_argument("--mode", choices=["full", "incremental"], default="incremental",
                        help="full = re-list every season in scope (default: only those touched)")
    parser.add_argument("--db", default=None, metavar="PATH_OR_URL",
                        help="DuckDB path or MotherDuck URL. Falls back to DUCKDB_PATH.")
    parser.add_argument("--leagues", default=None, metavar="ID1,ID2",
                        help="Comma-separated league ids ("
                             + ", ".join(f"{i} = {v['name']}" for i, v in LEAGUES.items())
                             + "). Default: all configured leagues.")
    parser.add_argument("--seasons", default=None, metavar="YEAR1,YEAR2",
                        help="Comma-separated Highlightly season years; overrides the date window.")
    parser.add_argument("--from-date", default=None, metavar="YYYY-MM-DD",
                        help="Start of the match-detail window.")
    parser.add_argument("--to-date", default=None, metavar="YYYY-MM-DD",
                        help="End of the match-detail window (default: today when --from-date is given).")
    parser.add_argument("--days-back", type=int, default=None, metavar="N",
                        help="Shorthand for a window of the last N days ending today.")
    parser.add_argument("--details-limit", type=int, default=None, metavar="N",
                        help="Cap match-detail calls this run (default: whatever budget allows).")
    parser.add_argument("--overwrite", action="store_true",
                        help="Refetch details that already exist (requires a date window or --seasons).")
    args = parser.parse_args()

    if "HIGHLIGHTLY_API_KEY" not in os.environ:
        log.error("HIGHLIGHTLY_API_KEY is not set — check your .env file")
        sys.exit(1)

    if args.days_back is not None and (args.from_date or args.to_date):
        log.error("--days-back cannot be combined with --from-date/--to-date")
        sys.exit(2)

    if args.overwrite and not (args.days_back is not None or args.from_date or args.seasons):
        log.error("--overwrite needs a scope (--days-back, --from-date or --seasons) — "
                  "unscoped it would refetch the same newest matches every run")
        sys.exit(2)

    leagues = None
    if args.leagues:
        leagues = [int(x) for x in args.leagues.split(",")]
        unknown = [l for l in leagues if l not in LEAGUES]
        if unknown:
            log.error("Unknown league ids %s — configured: %s", unknown,
                      {i: v["name"] for i, v in LEAGUES.items()})
            sys.exit(2)

    from_date = to_date = None
    if args.days_back is not None:
        to_date = date.today()
        from_date = to_date - timedelta(days=args.days_back)
    else:
        if args.from_date:
            from_date = _parse_date(args.from_date, "--from-date")
        if args.to_date:
            to_date = _parse_date(args.to_date, "--to-date")
        # A start with no end means "from there to now", which is what someone
        # seeding a backfill forward from a date means.
        if from_date and not to_date:
            to_date = date.today()
    if from_date and to_date and from_date > to_date:
        log.error("--from-date (%s) is after --to-date (%s)", from_date, to_date)
        sys.exit(2)

    seasons = [int(s) for s in args.seasons.split(",")] if args.seasons else None

    conn = connect(args.db)
    ensure_schema(conn)
    started_at = datetime.now(timezone.utc).replace(tzinfo=None)
    try:
        engine.run(conn, mode=args.mode, leagues=leagues, seasons=seasons,
                   from_date=from_date, to_date=to_date,
                   details_limit=args.details_limit, overwrite=args.overwrite)
        conn.execute(
            "INSERT INTO meta.ingestion_run_log VALUES (?, ?, ?, ?, ?, ?)",
            ["highlightly", args.mode, "success", started_at,
             datetime.now(timezone.utc).replace(tzinfo=None), None],
        )
    except Exception as exc:
        conn.execute(
            "INSERT INTO meta.ingestion_run_log VALUES (?, ?, ?, ?, ?, ?)",
            ["highlightly", args.mode, "failure", started_at,
             datetime.now(timezone.utc).replace(tzinfo=None), str(exc)],
        )
        raise
    finally:
        conn.close()


if __name__ == "__main__":
    main()
