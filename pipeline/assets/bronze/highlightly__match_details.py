""" @bruin
name: bronze.highlightly__match_details
image: python:3.12
secrets:
  - key: warehouse
depends:
  - bronze.highlightly__matches
@bruin """

import logging
import json
from datetime import date, timedelta
from itertools import zip_longest

from pipeline.helpers.bronze_schema import ensure_bronze_tables, insert_batch
from pipeline.helpers.highlightly import api
from pipeline.helpers.warehouse_connection import ingestion_connection, require_key, transaction
from pipeline.helpers.highlightly.api import BudgetExhausted
from pipeline.helpers.highlightly.config import (
    DETAILS_TABLE, FINISHED_STATES, LEAGUES, MATCHES_TABLE, seasons_covering, seasons_in_scope,
)

log = logging.getLogger(__name__)


def get_match_detail(match_id: int) -> dict | None:
    """
    The bundled payload for one match — events, statistics, venue and referee in
    a single call. This is why detail is one call per match rather than four.
    """
    rows = api.response_rows(api.get(f"/matches/{match_id}"))
    return rows[0] if rows else None

def pending_detail_matches(conn, league_id: int,
                           seasons: list, from_date=None, to_date=None,
                           overwrite: bool = False) -> list:
    """
    Finished matches whose detail is missing, newest first. With overwrite,
    every finished match in scope qualifies — existing detail rows get
    replaced. The nightly run overwrites its rolling window so late-arriving
    corrections (statistics trickle in after full-time) always converge;
    a scoped manual run with overwrite re-pulls whole seasons deliberately.

    Newest first is deliberate: without a date window the run should catch up
    on the most recent football before chipping into history, so an interrupted
    backfill always leaves the most-viewed data current.

    from_date/to_date narrow the selection to a window — manual backfills seed
    history a window at a time, and the nightly run passes a rolling
    last-N-days window the same way the Sportmonks ingest does.
    """
    if not seasons:
        return []
    placeholders = ",".join("?" * len(seasons))
    state_ph = ",".join("?" * len(FINISHED_STATES))
    params = [league_id, *seasons, *FINISHED_STATES]

    window = ""
    if from_date is not None:
        window += " AND m._fixture_date >= ?"
        params.append(from_date)
    if to_date is not None:
        window += " AND m._fixture_date <= ?"
        params.append(to_date)

    return conn.execute(
        f"""
        SELECT m.id, m._season_id, m._fixture_date
        FROM bronze.{MATCHES_TABLE} m
        LEFT JOIN bronze.{DETAILS_TABLE} d ON d.id = m.id
        WHERE m._league_id = ?
          AND m._season_id IN ({placeholders})
          {"" if overwrite else "AND d.id IS NULL"}
          -- json_extract_string, not the chained ->/->> form: under prepared
          -- statement binding DuckDB resolves -> to the array-index overload
          -- and fails casting the object to a number.
          AND json_extract_string(m.raw_json, '$.state.description') IN ({state_ph})
          {window}
        ORDER BY m._fixture_date DESC NULLS LAST
        """,
        params,
    ).fetchall()


def _interleaved_pending(conn, scopes: dict, from_date, to_date,
                         overwrite: bool) -> list:
    """
    Outstanding detail work across leagues as one queue: each league's pending
    matches newest-first, leagues alternating round-robin so the shared budget
    is split fairly instead of draining one league's backlog first.
    Returns [(league_id, match_id, season, fixture_date), ...].
    """
    per_league = [
        [(lid, *row) for row in pending_detail_matches(
            conn, lid, seasons, from_date=from_date, to_date=to_date,
            overwrite=overwrite)]
        for lid, seasons in scopes.items()
    ]
    return [item
            for bundle in zip_longest(*per_league)
            for item in bundle if item is not None]


def fetch_details(conn, scopes: dict, from_date=None, to_date=None,
                  limit: int = None, overwrite: bool = False) -> int:
    """
    Spend the remaining budget on missing match details — or, with overwrite,
    on every finished match in scope, replacing what is already stored.

    Writes in batches so an exhausted budget mid-run still persists everything
    already fetched — the next run picks up exactly where this one stopped.
    """
    pending = _interleaved_pending(conn, scopes, from_date, to_date, overwrite)
    if not pending:
        log.info("no match details outstanding for this scope")
        return 0

    budget = api.budget_left()
    take = min(len(pending), budget if limit is None else min(budget, limit))
    log.info("%d details outstanding, budget allows %d this run", len(pending), take)

    batch, written = [], 0
    try:
        for league_id, match_id, season, fixture_date in pending[:take]:
            detail = get_match_detail(match_id)
            if detail is None:
                continue
            batch.append((match_id, json.dumps(detail), season, fixture_date, league_id))
            if len(batch) >= 50:
                written += _flush(conn, batch)
                batch = []
    except BudgetExhausted as exc:
        log.info("stopping detail fetch: %s", exc)
    finally:
        written += _flush(conn, batch)

    log.info("%d match details written", written)
    return written


def _flush(conn, batch: list) -> int:
    if not batch:
        return 0
    with transaction(conn):
        conn.execute(
            f"DELETE FROM bronze.{DETAILS_TABLE} WHERE id IN (SELECT unnest(?))",
            [[row[0] for row in batch]],
        )
        insert_batch(conn, DETAILS_TABLE, batch)
    return len(batch)


def main():
    with ingestion_connection() as (warehouse, live, full):
        conn = warehouse.client
        ensure_bronze_tables(conn, [DETAILS_TABLE])
        if not live:
            return

        require_key("HIGHLIGHTLY_API_KEY")
        today = date.today()
        start = today - timedelta(days=7)
        scopes = {
            league_id: seasons_in_scope(league_id, today) if full else seasons_covering(league_id, start, today)
            for league_id in LEAGUES
        }
        fetch_details(
            conn, scopes, from_date=None if full else start,
            to_date=None if full else today, overwrite=not full,
        )


if __name__ == "__main__":
    main()
