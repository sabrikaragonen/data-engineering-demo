""" @bruin
name: bronze.sportmonks__tv_stations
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
        "table":    "sportmonks__tv_stations",
        "path":     "/tv-stations",
        "strategy": "static",
        "delete":   "global",
        "includes": "",
        "modes":    ["full", "incremental"],
    },
)


def materialize():
    from pipeline.helpers.sportmonks.asset import materialize_reference

    return materialize_reference(ENDPOINTS[0])
