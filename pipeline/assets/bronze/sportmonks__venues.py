""" @bruin
name: bronze.sportmonks__venues
image: python:3.12
secrets:
  - key: warehouse
depends:
  - bronze.sportmonks__seasons
@bruin """

ENDPOINTS = (
    {
        "table":    "sportmonks__venues",
        "path":     "/venues/seasons/{season_id}",
        "strategy": "season_based",
        "delete":   "seasonal",
        "includes": "country;city",
        "modes":    ["full", "incremental"],
    },
)


if __name__ == "__main__":
    from pipeline.helpers.sportmonks.asset import ingest

    ingest(ENDPOINTS)
