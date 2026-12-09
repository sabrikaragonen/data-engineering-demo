""" @bruin
name: bronze.sportmonks__rounds
image: python:3.12
secrets:
  - key: warehouse
depends:
  - bronze.sportmonks__seasons
@bruin """

ENDPOINTS = (
    {
        "table":       "sportmonks__rounds",
        "path":        "/rounds/seasons/{season_id}",
        "strategy":    "season_based",
        "delete":      "seasonal",
        "includes":    "sport;league;season;stage;fixtures;statistics",
        "context_key": "round_map",
        "modes":       ["full", "incremental"],
    },
)


if __name__ == "__main__":
    from pipeline.helpers.sportmonks.asset import ingest

    ingest(ENDPOINTS)
