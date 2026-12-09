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
from itertools import zip_longest

from pipeline.helpers.highlightly import api, db
from pipeline.helpers.highlightly.api import BudgetExhausted
from pipeline.helpers.highlightly.config import DETAILS_TABLE

log = logging.getLogger(__name__)


def _interleaved_pending(conn, scopes: dict, from_date, to_date,
                         overwrite: bool) -> list:
    """
    Outstanding detail work across leagues as one queue: each league's pending
    matches newest-first, leagues alternating round-robin so the shared budget
    is split fairly instead of draining one league's backlog first.
    Returns [(league_id, match_id, season, fixture_date), ...].
    """
    per_league = [
        [(lid, *row) for row in db.pending_detail_matches(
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
            detail = api.get_match_detail(match_id)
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
    db.delete_details(conn, [r[0] for r in batch])
    db.insert_batch(conn, DETAILS_TABLE, batch)
    return len(batch)

if __name__ == "__main__":
    from pipeline.helpers.highlightly.engine import refresh_asset

    refresh_asset(DETAILS_TABLE, load_details=fetch_details)
