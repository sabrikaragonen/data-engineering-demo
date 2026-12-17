""" @bruin
name: bronze.highlightly__matches
connection: warehouse
image: python:3.12
interval_modifiers:
  start: -6d
  end: 1d
secrets:
  - key: warehouse
depends:
  - bronze.highlightly__standings
custom_checks:
- name: highlightly__matches_freshness
  query: SELECT 1 FROM bronze.highlightly__matches HAVING coalesce(max(_ingested_at) < current_timestamp - INTERVAL '49 hours',
    true)
  count: 0
@bruin """

import logging
import json

from pipeline.helpers.bronze_schema import ensure_bronze_tables, insert_batch
from pipeline.helpers.highlightly import api
from pipeline.helpers.highlightly.api import BudgetExhausted
from pipeline.helpers.warehouse_connection import ingestion_connection, require_key, run_dates, transaction
from pipeline.helpers.highlightly.config import (
    LEAGUES, MATCHES_TABLE, PAGE_LIMIT, seasons_covering,
)

log = logging.getLogger(__name__)


def get_match_list(league_id: int, season: int) -> list:
    """
    Every match in a season, paginated. ~340-380 matches -> 4 calls.

    BudgetExhausted mid-pagination propagates to the caller — the partial list
    is discarded and the season's existing bronze rows stay untouched, so an
    underfunded run never leaves a season half-listed.
    """
    matches = {}
    offset, total = 0, None
    while True:
        payload = api.get("/matches", {
            "leagueId": league_id,
            "season": season,
            "limit": PAGE_LIMIT,
            "offset": offset,
        })
        batch = api.response_rows(payload)
        if isinstance(payload, dict):
            reported_total = (payload.get("pagination") or {}).get("totalCount")
            if reported_total is not None:
                total = int(reported_total)
        for match in batch:
            match_id = match["id"]
            if match_id is None or match_id in matches:
                raise ValueError(f"Invalid or repeated Highlightly match ID {match_id} for {league_id}/{season}")
            matches[match_id] = match
        offset += len(batch)
        if total is not None:
            if offset == total:
                break
            if not batch or offset > total:
                raise ValueError(f"Expected {total} Highlightly matches for {league_id}/{season}, received {offset}")
        elif len(batch) < PAGE_LIMIT:
            break
    log.info("league %s season %s: %d matches listed", league_id, season, len(matches))
    return list(matches.values())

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
    with ingestion_connection() as (warehouse, live, _):
        conn = warehouse.client
        ensure_bronze_tables(conn, [MATCHES_TABLE])
        if not live:
            return

        require_key("HIGHLIGHTLY_API_KEY")
        start, end = run_dates()
        scopes = {
            league_id: seasons_covering(league_id, start, end)
            for league_id in LEAGUES
        }
        try:
            for league_id, seasons in scopes.items():
                for season in seasons:
                    refresh_match_list(conn, league_id, season)
        except BudgetExhausted as exc:
            log.error("daily quota exhausted: %s", exc)
            raise


if __name__ == "__main__":
    main()
