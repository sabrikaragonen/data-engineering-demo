""" @bruin
name: bronze.sportmonks__transfers
image: python:3.12
secrets:
  - key: warehouse
depends:
  - bronze.sportmonks__teams
@bruin """

from pipeline.helpers.sportmonks.engine import load_table, prepare_tables
from pipeline.helpers.warehouse_connection import ingestion_connection, require_key, transaction

FULL_ENDPOINT = {
    # Incoming + outgoing transfers per in-scope team. The endpoint returns
    # both directions; derive direction downstream by comparing
    # from_team_id / to_team_id against the team. The counterparty club
    # (fromTeam/toTeam) is frequently foreign and NOT in bronze teams, so
    # the embedded objects are the only source for its name/logo/country.
    # Fee `amount` (EUR) is populated only for a subset of permanent moves
    # from ~2025 onward; loans / free transfers / end-of-loan have none.
    #
    # FULL ONLY.  Walking all 36 teams' complete history is ~505 requests at
    # the 25-per-page cap — nearly three times the hourly budget for the
    # Transfer entity — so it is reserved for backfills, where spanning
    # several windows is acceptable. The nightly uses the date entry below.
    # date_field stamps _fixture_date on every row so those date-window
    # deletes can find and replace what this backfill wrote.
    "table":      "sportmonks__transfers",
    "path":       "/transfers/teams/{team_id}",
    "strategy":   "team_based",
    "delete":     "global",
    "includes":   "player;fromTeam;toTeam;type;position;detailedPosition",
    "date_field": "date",
    "modes":      ["full"],
}

INCREMENTAL_ENDPOINT = {
    # INCREMENTAL ONLY.  The same transfers, reached by date instead of by
    # team: ~8 pages covers a week of transfers worldwide, against ~505 for
    # the team walk. The endpoint is global and carries no league_id, so the
    # window is filtered down to the in-scope teams client-side.
    #
    # The API rejects a range wider than 31 days, so days_back + days_forward
    # must stay inside it. 21 back catches late-registered moves, 7 forward
    # catches future-dated ones.
    "table":        "sportmonks__transfers",
    "path":         "/transfers/between/{from_date}/{to_date}",
    "strategy":     "date_based",
    "delete":       "date_window",
    "includes":     "player;fromTeam;toTeam;type;position;detailedPosition",
    "date_field":   "date",
    "league_filter": False,   # transfers carry no league_id
    "team_filter":   True,    # keep moves involving an in-scope team
    "days_back":     21,
    "days_forward":  7,
    "modes":        ["incremental"],
}


def main():
    with ingestion_connection() as (warehouse, live, full):
        conn = warehouse.client
        prepare_tables(conn, (FULL_ENDPOINT, INCREMENTAL_ENDPOINT))
        if live:
            require_key("SPORTMONKS_API_KEY")
            with transaction(conn):
                load_table(conn, FULL_ENDPOINT if full else INCREMENTAL_ENDPOINT, "full" if full else "incremental")


if __name__ == "__main__":
    main()
