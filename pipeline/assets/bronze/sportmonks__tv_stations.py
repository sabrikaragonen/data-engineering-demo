""" @bruin
name: bronze.sportmonks__tv_stations
image: python:3.12
secrets:
  - key: warehouse
@bruin """

ENDPOINTS = (
    {
        "table":    "sportmonks__tv_stations",
        "path":     "/tv-stations",
        "strategy": "static",
        "delete":   "global",
        "includes": "",
        "modes":    ["full", "incremental"],
    },
)


if __name__ == "__main__":
    from pipeline.helpers.sportmonks.asset import ingest

    ingest(ENDPOINTS)
