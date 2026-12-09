""" @bruin
name: bronze.sportmonks__stages
image: python:3.12
secrets:
  - key: warehouse
depends:
  - bronze.sportmonks__seasons
@bruin """

ENDPOINTS = (
    {
        "table":       "sportmonks__stages",
        "path":        "/stages/seasons/{season_id}",
        "strategy":    "season_based",
        "delete":      "seasonal",
        "includes":    "league;season;type;rounds;currentRound;topscorers;statistics",
        # stage_map built here is consumed by stage_topscorers / stage_statistics below
        "context_key": "stage_map",
        "modes":       ["full", "incremental"],
    },
)


if __name__ == "__main__":
    from pipeline.helpers.sportmonks.asset import ingest

    ingest(ENDPOINTS)
