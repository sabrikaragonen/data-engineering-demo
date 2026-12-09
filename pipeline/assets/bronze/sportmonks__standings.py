""" @bruin
name: bronze.sportmonks__standings
image: python:3.12
secrets:
  - key: warehouse
depends:
  - bronze.sportmonks__seasons
@bruin """

ENDPOINTS = (
    {
        "table":    "sportmonks__standings",
        "path":     "/standings/seasons/{season_id}",
        "strategy": "season_based",
        "delete":   "seasonal",
        "includes": "participant;details;rule;form;season;league;stage;group;round",
        "modes":    ["full", "incremental"],
    },
)


if __name__ == "__main__":
    from pipeline.helpers.sportmonks.asset import ingest

    ingest(ENDPOINTS)
