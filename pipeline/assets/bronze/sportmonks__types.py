""" @bruin
name: bronze.sportmonks__types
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
        "table":    "sportmonks__types",
        # Lookup table for every type_id referenced in other tables
        "path":     "/types",
        "base":     CORE_API_BASE,
        "strategy": "static",
        "delete":   "global",
        "includes": "",
        "modes":    ["full", "incremental"],
    },
)


def materialize():
    from pipeline.helpers.sportmonks.asset import materialize_reference

    return materialize_reference(ENDPOINTS[0])
