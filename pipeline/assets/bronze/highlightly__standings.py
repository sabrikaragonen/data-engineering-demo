""" @bruin
name: bronze.highlightly__standings
image: python:3.12
secrets:
  - key: warehouse
@bruin """

import logging
import json

from pipeline.helpers.highlightly import api, db
from pipeline.helpers.highlightly.config import LEAGUES, STANDINGS_TABLE

log = logging.getLogger(__name__)


def refresh_standings(conn, league_id: int, season: int) -> int:
    groups = api.get_standings(league_id, season)
    if not groups:
        return 0
    db.delete_season(conn, STANDINGS_TABLE, league_id, season)
    db.insert_batch(conn, STANDINGS_TABLE, [
        (None, json.dumps(g), season, None, league_id) for g in groups
    ])
    log.info("%s season %s: %d standings groups written",
             LEAGUES[league_id]["name"], season, len(groups))
    return len(groups)

if __name__ == "__main__":
    from pipeline.helpers.highlightly.engine import refresh_asset

    refresh_asset(STANDINGS_TABLE, refresh=refresh_standings)
