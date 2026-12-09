""" @bruin
name: bronze.sportmonks__round_statistics
image: python:3.12
secrets:
  - key: warehouse
depends:
  - bronze.sportmonks__rounds
  - bronze.sportmonks__seasons
@bruin """

ENDPOINTS = (
    {
        "table":    "sportmonks__round_statistics",
        "path":     "/statistics/rounds/{round_id}",
        "strategy": "round_based",
        "delete":   "seasonal",
        "includes": "type;participant",
        "modes":    ["full", "incremental"],
    },
)


if __name__ == "__main__":
    from pipeline.helpers.sportmonks.asset import ingest

    ingest(ENDPOINTS)
