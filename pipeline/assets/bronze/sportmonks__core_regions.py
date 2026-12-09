""" @bruin
name: bronze.sportmonks__core_regions
image: python:3.12
secrets:
  - key: warehouse
@bruin """

from pipeline.helpers.sportmonks.config import CORE_API_BASE

ENDPOINTS = (
    {
        "table":        "sportmonks__core_regions",
        "path":         "/regions",
        "base":         CORE_API_BASE,
        "strategy":     "static",
        "delete":       "global",
        "includes":     "",
        # Filter to league countries only — global dataset is 3000+ rows.
        # 320 = Denmark, 1161 = Scotland (Scotland currently has 0 regions
        # in the core data, but keep it in the filter for when that changes).
        "extra_params": {"filters": "regionCountries:320,1161"},
        "modes":        ["full", "incremental"],
    },
)


if __name__ == "__main__":
    from pipeline.helpers.sportmonks.asset import ingest

    ingest(ENDPOINTS)
