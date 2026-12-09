""" @bruin
name: bronze.sportmonks__league
image: python:3.12
secrets:
  - key: warehouse
@bruin """

ENDPOINTS = (
    {
        "table":    "sportmonks__league",
        # {league_id} → engine loops over LEAGUE_IDS, one call per league
        "path":     "/leagues/{league_id}",
        "strategy": "static",
        "delete":   "global",
        "includes": "sport;country;stages;currentSeason;seasons",
        "modes":    ["full", "incremental"],
    },
)


if __name__ == "__main__":
    from pipeline.helpers.sportmonks.asset import ingest

    ingest(ENDPOINTS)
