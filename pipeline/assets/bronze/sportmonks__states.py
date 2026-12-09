""" @bruin
name: bronze.sportmonks__states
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


def materialize():
    from pipeline.helpers.sportmonks.asset import materialize_reference

    return materialize_reference(ENDPOINTS[0])
