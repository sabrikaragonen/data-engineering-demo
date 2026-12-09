""" @bruin
name: bronze.sportmonks__topscorers
image: python:3.12
secrets:
  - key: warehouse
depends:
  - bronze.sportmonks__seasons
@bruin """

ENDPOINTS = (
    {
        "table":    "sportmonks__topscorers",
        "path":     "/topscorers/seasons/{season_id}",
        "strategy": "season_based",
        "delete":   "seasonal",
        "includes": "player;participant;type;season;stage",
        "modes":    ["full", "incremental"],
    },
)


if __name__ == "__main__":
    from pipeline.helpers.sportmonks.asset import ingest

    ingest(ENDPOINTS)
