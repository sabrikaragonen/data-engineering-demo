""" @bruin
name: bronze.highlightly__standings
connection: warehouse
image: python:3.12
interval_modifiers:
  start: -6d
  end: 1d
secrets:
  - key: warehouse
custom_checks:
- name: highlightly__standings_freshness
  query: SELECT 1 FROM bronze.highlightly__standings HAVING coalesce(max(_ingested_at) < current_timestamp - INTERVAL '49
    hours', true)
  count: 0
@bruin """

import logging
import json

import requests

from pipeline.helpers.bronze_schema import ensure_bronze_tables, insert_batch
from pipeline.helpers.highlightly import api
from pipeline.helpers.highlightly.api import BudgetExhausted
from pipeline.helpers.warehouse_connection import ingestion_connection, require_key, run_dates, transaction
from pipeline.helpers.highlightly.config import (
    LEAGUES, STANDINGS_TABLE, seasons_covering,
)

log = logging.getLogger(__name__)


def get_standings(league_id: int, season: int) -> list:
    """
    Standings groups for a season (Liga MX answers two: Apertura and Clausura).
    The response is a {groups, league} envelope, NOT the usual {data, ...} one;
    unwrap it so bronze gets one row per group and the group name (e.g.
    "Liga MX: Apertura") survives at the top level of raw_json.
    A season with no table yet (fixtures published, nothing played) may answer
    4xx — that is absence of data, not an error.
    """
    try:
        payload = api.get("/standings", {"leagueId": league_id, "season": season})
        if isinstance(payload, dict) and "groups" in payload:
            return payload["groups"] or []
        return api.response_rows(payload)
    except requests.HTTPError as exc:
        if exc.response is not None and 400 <= exc.response.status_code < 500:
            log.info("league %s season %s: no standings available (%d)",
                     league_id, season, exc.response.status_code)
            return []
        raise

def refresh_standings(conn, league_id: int, season: int) -> int:
    groups = get_standings(league_id, season)
    if not groups:
        return 0
    with transaction(conn):
        conn.execute(
            f"DELETE FROM bronze.{STANDINGS_TABLE} WHERE _league_id = ? AND _season_id = ?",
            [league_id, season],
        )
        insert_batch(conn, STANDINGS_TABLE, [
            (None, json.dumps(g), season, None, league_id) for g in groups
        ])
    log.info("%s season %s: %d standings groups written",
             LEAGUES[league_id]["name"], season, len(groups))
    return len(groups)


def main():
    with ingestion_connection() as (warehouse, live, _):
        conn = warehouse.client
        ensure_bronze_tables(conn, [STANDINGS_TABLE])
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
                    refresh_standings(conn, league_id, season)
        except BudgetExhausted as exc:
            log.error("daily quota exhausted: %s", exc)
            raise


if __name__ == "__main__":
    main()
