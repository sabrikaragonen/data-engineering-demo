""" @bruin
name: bronze.highlightly__matches
image: python:3.12
secrets:
  - key: warehouse
depends:
  - bronze.highlightly__standings
@bruin """

import logging
import json
from datetime import date, timedelta

from pipeline.helpers.bronze_schema import ensure_bronze_tables, insert_batch
from pipeline.helpers.highlightly import api
from pipeline.helpers.highlightly.api import BudgetExhausted
from pipeline.helpers.warehouse_connection import ingestion_connection, require_key, transaction
from pipeline.helpers.highlightly.config import (
    LEAGUES, MATCHES_TABLE, PAGE_LIMIT, seasons_covering, seasons_in_scope,
)

log = logging.getLogger(__name__)


def get_match_list(league_id: int, season: int) -> list:
    """
    Every match in a season, paginated. ~340-380 matches -> 4 calls.

    BudgetExhausted mid-pagination propagates to the caller — the partial list
    is discarded and the season's existing bronze rows stay untouched, so an
    underfunded run never leaves a season half-listed.
    """
    out, offset = [], 0
    while True:
        payload = api.get("/matches", {
            "leagueId": league_id,
            "season": season,
            "limit": PAGE_LIMIT,
            "offset": offset,
        })
        batch = api.response_rows(payload)
        out.extend(batch)
        total = (payload.get("pagination") or {}).get("totalCount") if isinstance(payload, dict) else None
        offset += PAGE_LIMIT
        if not batch or (total is not None and offset >= total) or len(batch) < PAGE_LIMIT:
            break
    log.info("league %s season %s: %d matches listed", league_id, season, len(out))
    return out

def _match_date(record: dict):
    raw = record.get("date")
    return str(raw)[:10] if raw else None


def refresh_match_list(conn, league_id: int, season: int) -> int:
    """Re-list a season and replace its rows. 4 calls for a full season."""
    matches = get_match_list(league_id, season)
    if not matches:
        log.info("%s season %s: no matches returned, leaving existing rows alone",
                 LEAGUES[league_id]["name"], season)
        return 0
    with transaction(conn):
        conn.execute(
            f"DELETE FROM bronze.{MATCHES_TABLE} WHERE _league_id = ? AND _season_id = ?",
            [league_id, season],
        )
        insert_batch(conn, MATCHES_TABLE, [
            (m.get("id"), json.dumps(m), season, _match_date(m), league_id)
            for m in matches
        ])
    log.info("%s season %s: %d matches written",
             LEAGUES[league_id]["name"], season, len(matches))
    return len(matches)


def main():
    with ingestion_connection() as (warehouse, live, full):
        conn = warehouse.client
        ensure_bronze_tables(conn, [MATCHES_TABLE])
        if not live:
            return

        require_key("HIGHLIGHTLY_API_KEY")
        today = date.today()
        start = today - timedelta(days=7)
        scopes = {
            league_id: seasons_in_scope(league_id, today) if full else seasons_covering(league_id, start, today)
            for league_id in LEAGUES
        }
        try:
            for league_id, seasons in scopes.items():
                for season in seasons:
                    refresh_match_list(conn, league_id, season)
        except BudgetExhausted as exc:
            log.warning("daily quota exhausted: %s", exc)


if __name__ == "__main__":
    main()
