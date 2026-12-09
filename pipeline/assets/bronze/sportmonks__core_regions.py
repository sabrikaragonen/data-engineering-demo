""" @bruin
name: bronze.sportmonks__core_regions
image: python:3.12
connection: warehouse
materialization:
  type: table
  strategy: create+replace
parameters:
  enforce_schema: true
columns:
  - name: id
    type: bigint
  - name: raw_json
    type: json
  - name: _season_id
    type: integer
  - name: _fixture_date
    type: date
  - name: _league_id
    type: integer
  - name: _ingested_at
    type: timestamp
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


def materialize():
    from pipeline.helpers.sportmonks.asset import materialize_reference

    return materialize_reference(ENDPOINTS[0])
