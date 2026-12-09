"""
Highlightly bronze ingestion — league-agnostic over config.LEAGUES.

Two passes per run:

  1. Season lists + standings — cheap (4-5 calls per season) and refreshed
     whole, because the list also carries scheduled fixtures, states and
     scores that the site needs current. Only the seasons a run actually
     touches are re-listed.
  2. Match details — the expensive pass, one call per finished match. Scoped
     to the date window when given, otherwise newest-first across the whole
     scope. Leagues are interleaved round-robin so they share the daily
     budget fairly: without it, a league added later would starve
     indefinitely behind an older league's backlog.

Nothing tracks progress except the data: the work outstanding is the finished
matches in `matches` with no row in `match_details`, so an interrupted run
resumes simply by being run again.
"""

import logging
from datetime import date, timedelta

from ..bronze_schema import ensure_bronze_tables
from ..warehouse_connection import ingestion_connection, require_key
from . import api
from . import db
from .api import BudgetExhausted
from .config import (
    LEAGUES,
    current_season,
    seasons_covering,
    seasons_in_scope,
)

log = logging.getLogger(__name__)


def run(conn, mode: str = "incremental", leagues: list = None, seasons: list = None,
        from_date=None, to_date=None, details_limit: int = None,
        overwrite: bool = False, refreshers=None, load_details=None) -> None:
    """
    mode      full        re-list every season in scope
              incremental re-list only the seasons the run touches
    leagues   league ids to run (default: every configured league)
    seasons   explicit season scope; overrides what the window would imply
    from/to   date window for the detail pass (and, absent an explicit season
              scope, the seasons that get re-listed)
    refreshers / load_details  select the operations for a Bruin asset
    overwrite refetch details that already exist (window/season-scoped only —
              run.py refuses it unscoped)
    """
    manual_run = refreshers is None
    if manual_run:
        from pipeline.assets.bronze.highlightly__match_details import fetch_details
        from pipeline.assets.bronze.highlightly__matches import refresh_match_list
        from pipeline.assets.bronze.highlightly__standings import refresh_standings

        refreshers = (refresh_match_list, refresh_standings)
        load_details = fetch_details
    league_ids = leagues or list(LEAGUES)

    scopes = {}
    for lid in league_ids:
        if seasons:
            scopes[lid] = seasons
        elif from_date and to_date:
            scopes[lid] = seasons_covering(lid, from_date, to_date)
        else:
            scopes[lid] = seasons_in_scope(lid)

    if not any(scopes.values()):
        log.warning("no seasons in scope — nothing to do "
                    "(a window before first_season resolves to nothing)")
        return

    try:
        for lid in scopes if refreshers else ():
            # Historical seasons are finished and do not change, so re-listing
            # them on every run would waste 4 calls each. Incremental lists
            # only what the run touches; full re-lists the whole scope.
            if mode == "full" or seasons or (from_date and to_date):
                to_list = scopes[lid]
            else:
                to_list = [s for s in scopes[lid] if s == current_season()]
            log.info("%s: mode=%s scope=%s listing=%s window=%s..%s",
                     LEAGUES[lid]["name"], mode, scopes[lid], to_list,
                     from_date or "-", to_date or "-")
            for season in to_list:
                for refresh in refreshers:
                    refresh(conn, lid, season)
    except BudgetExhausted as exc:
        log.warning("budget spent during listing: %s", exc)
        return

    if load_details:
        load_details(conn, scopes, from_date=from_date, to_date=to_date,
                      limit=details_limit, overwrite=overwrite)

    # Remaining budget is only known once the API has answered, so the verified
    # figure lands here rather than at the top of the run.
    log.info("calls used this run: %d (remaining %d)", api.calls_made(), api.remaining())
    for lid in league_ids if manual_run else ():
        log.info("%s coverage:", LEAGUES[lid]["name"])
        for season, listed, finished, detailed in db.coverage(conn, lid):
            pct = (detailed / finished * 100) if finished else 0.0
            log.info("  season %s: %d listed, %d finished, %d detailed (%.0f%%)",
                     season, listed, finished, detailed, pct)



def refresh_asset(table, *, refresh=None, load_details=None):
    """Apply the shared schedule to the loader defined in a Highlightly asset."""
    with ingestion_connection() as (warehouse, live, full):
        con = warehouse.client
        ensure_bronze_tables(con, [table])
        if not live:
            return

        require_key("HIGHLIGHTLY_API_KEY")
        refreshers = (refresh,) if refresh else ()
        if full:
            run(con, mode="full", refreshers=refreshers, load_details=load_details)
        else:
            today = date.today()
            run(
                con, from_date=today - timedelta(days=7), to_date=today,
                overwrite=True, refreshers=refreshers, load_details=load_details,
            )
