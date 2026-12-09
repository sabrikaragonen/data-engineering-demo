""" @bruin
name: bronze.sportmonks__referees
image: python:3.12
secrets:
  - key: warehouse
depends:
  - bronze.sportmonks__seasons
@bruin """

ENDPOINTS = (
    {
        "table":    "sportmonks__referees",
        "path":     "/referees/seasons/{season_id}",
        "strategy": "season_based",
        "delete":   "seasonal",
        "includes": "sport;country;statistics;nationality;city",
        "modes":    ["full", "incremental"],
    },
)


if __name__ == "__main__":
    from pipeline.helpers.sportmonks.asset import ingest

    ingest(ENDPOINTS)
