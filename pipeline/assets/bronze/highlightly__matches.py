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

from pipeline.helpers.highlightly import api, db
from pipeline.helpers.highlightly.config import LEAGUES, MATCHES_TABLE

log = logging.getLogger(__name__)


def _match_date(record: dict):
    raw = record.get("date")
    return str(raw)[:10] if raw else None


def refresh_match_list(conn, league_id: int, season: int) -> int:
    """Re-list a season and replace its rows. 4 calls for a full season."""
    matches = api.get_match_list(league_id, season)
    if not matches:
        log.info("%s season %s: no matches returned, leaving existing rows alone",
                 LEAGUES[league_id]["name"], season)
        return 0
    db.delete_season(conn, MATCHES_TABLE, league_id, season)
    db.insert_batch(conn, MATCHES_TABLE, [
        (m.get("id"), json.dumps(m), season, _match_date(m), league_id)
        for m in matches
    ])
    log.info("%s season %s: %d matches written",
             LEAGUES[league_id]["name"], season, len(matches))
    return len(matches)

if __name__ == "__main__":
    from pipeline.helpers.highlightly.engine import refresh_asset

    refresh_asset(MATCHES_TABLE, refresh=refresh_match_list)
