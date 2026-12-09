""" @bruin
name: bronze.sportmonks__core_continents
image: python:3.12
secrets:
  - key: warehouse
@bruin """

from pipeline.helpers.sportmonks.config import CORE_API_BASE

ENDPOINTS = (
    {
        "table":    "sportmonks__core_continents",
        "path":     "/continents",
        "base":     CORE_API_BASE,
        "strategy": "static",
        "delete":   "global",
        "includes": "",
        "modes":    ["full", "incremental"],
    },
)


if __name__ == "__main__":
    from pipeline.helpers.sportmonks.asset import ingest

    ingest(ENDPOINTS)
