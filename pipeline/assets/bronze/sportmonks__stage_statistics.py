""" @bruin
name: bronze.sportmonks__stage_statistics
image: python:3.12
secrets:
  - key: warehouse
depends:
  - bronze.sportmonks__seasons
  - bronze.sportmonks__stages
@bruin """

ENDPOINTS = (
    {
        "table":    "sportmonks__stage_statistics",
        "path":     "/statistics/stages/{stage_id}",
        "strategy": "stage_based",
        "delete":   "seasonal",
        "includes": "type;participant",
        "modes":    ["full", "incremental"],
    },
)


if __name__ == "__main__":
    from pipeline.helpers.sportmonks.asset import ingest

    ingest(ENDPOINTS)
