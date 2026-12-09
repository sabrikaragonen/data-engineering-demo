""" @bruin
name: bronze.highlightly__match_details
image: python:3.12
connection: warehouse
full_refresh_restricted: true
interval_modifiers:
  start: -6d
  end: 1d
materialization:
  type: table
  strategy: merge
parameters:
  enforce_schema: true
columns:
  - name: id
    type: bigint
    primary_key: true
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
depends:
  - bronze.highlightly__matches
@bruin """

from pipeline.helpers.bronze_schema import bronze_arrow_table
from pipeline.helpers.highlightly import api
from pipeline.helpers.highlightly.config import MATCHES_TABLE
from pipeline.helpers.warehouse_connection import ingestion_connection, require_key, run_dates, table_exists

DETAILS_TABLE = "highlightly__match_details"
FINISHED_STATES = ("Finished", "Finished after extra time", "Finished after penalties")


def materialize():
    with ingestion_connection() as (warehouse, live, _):
        con = warehouse.client
        if not live:
            if table_exists(con, "bronze", DETAILS_TABLE):
                return None
            return bronze_arrow_table([])

        require_key("HIGHLIGHTLY_API_KEY")
        start, end = run_dates()
        matches = con.execute(
            f"""
            SELECT id, _season_id, _fixture_date, _league_id
            FROM bronze.{MATCHES_TABLE}
            WHERE _fixture_date BETWEEN ? AND ?
              AND json_extract_string(raw_json, '$.state.description') IN (SELECT unnest(?))
            QUALIFY row_number() OVER (
                PARTITION BY id ORDER BY _ingested_at DESC, _fixture_date DESC, _league_id
            ) = 1
            ORDER BY _fixture_date, id
            """,
            [start, end, list(FINISHED_STATES)],
        ).fetchall()

    if len(matches) > api.budget_left():
        raise api.BudgetExhausted(
            f"{len(matches)} match details for {start} through {end} exceed the known "
            "call budget. Run narrower partitions or configure the budget for your plan."
        )

    # Materialization starts only after every match in this interval is fetched.
    rows = []
    for match_id, season, fixture_date, league_id in matches:
        payload = api.response_rows(api.get(f"/matches/{match_id}"))
        if not payload:
            raise ValueError(f"No Highlightly detail returned for finished match {match_id}")
        rows.append((match_id, payload[0], season, fixture_date, league_id))
    return bronze_arrow_table(rows)
