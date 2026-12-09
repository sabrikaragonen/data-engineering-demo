""" @bruin
name: bronze.highlightly__standings
image: python:3.12
secrets:
  - key: warehouse
@bruin """

import logging
import json
from datetime import date, timedelta

import requests

from pipeline.helpers.bronze_schema import ensure_bronze_tables, insert_batch
from pipeline.helpers.highlightly import api
from pipeline.helpers.highlightly.api import BudgetExhausted
from pipeline.helpers.warehouse_connection import ingestion_connection, require_key, transaction
from pipeline.helpers.highlightly.config import (
    LEAGUES, STANDINGS_TABLE, seasons_covering, seasons_in_scope,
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
    with ingestion_connection() as (warehouse, live, full):
        conn = warehouse.client
        ensure_bronze_tables(conn, [STANDINGS_TABLE])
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
                    refresh_standings(conn, league_id, season)
        except BudgetExhausted as exc:
            log.warning("daily quota exhausted: %s", exc)


if __name__ == "__main__":
    main()
