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
custom_checks:
- name: sportmonks__types_freshness
  query: SELECT 1 FROM bronze.sportmonks__types HAVING coalesce(max(_ingested_at) < current_timestamp - INTERVAL '49 hours',
    true)
  count: 0
@bruin """

from pipeline.helpers.bronze_schema import raw_json_rows
from pipeline.helpers.sportmonks.api import endpoint_params, get_paginated
from pipeline.helpers.sportmonks.config import CORE_API_BASE
from pipeline.helpers.warehouse_connection import ingestion_connection, require_key, table_exists

ENDPOINT = {
    "table":    "sportmonks__types",
    # Lookup table for every type_id referenced in other tables
    "path":     "/types",
    "base":     CORE_API_BASE,
    "strategy": "static",
    "delete":   "global",
    "includes": "",
}


def materialize():
    with ingestion_connection() as (warehouse, live, _):
        if not live:
            if table_exists(warehouse.client, "bronze", ENDPOINT["table"]):
                return None
            return raw_json_rows([])

    require_key("SPORTMONKS_API_KEY")
    records = get_paginated(ENDPOINT["path"], endpoint_params(ENDPOINT), CORE_API_BASE)
    return raw_json_rows(records)
