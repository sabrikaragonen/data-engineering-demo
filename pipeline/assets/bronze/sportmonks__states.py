""" @bruin
name: bronze.sportmonks__states
image: python:3.12
secrets:
  - key: warehouse
@bruin """

ENDPOINTS = (
    {
        "table":    "sportmonks__states",
        # Match state reference (Not Started, HT, FT, etc.)
        "path":     "/states",
        "strategy": "static",
        "delete":   "global",
        "includes": "",
        "modes":    ["full", "incremental"],
    },
)


if __name__ == "__main__":
    from pipeline.helpers.sportmonks.asset import ingest

    ingest(ENDPOINTS)
