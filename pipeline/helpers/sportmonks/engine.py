"""Shared Sportmonks endpoint refreshes for a Bruin run window."""

import json
import logging
from datetime import date, timedelta

from .api import endpoint_params, get_paginated
from .config import (
    API_BASE,
    DATE_CHUNK_DAYS,
    LEAGUE_IDS,
)
from ..bronze_schema import ensure_bronze_tables, insert_batch
from ..warehouse_connection import run_dates

log = logging.getLogger(__name__)


# ── Helpers ────────────────────────────────────────────────────────────────────

def prepare_tables(conn, entries) -> None:
    """Create bronze schema and tables; migrate old schemas gracefully."""
    tables = dict.fromkeys(entry["table"] for entry in entries)
    date_tables = {entry["table"] for entry in entries if entry["delete"] == "date_window"}
    seasonal_tables = {entry["table"] for entry in entries if entry["delete"] == "seasonal"}
    ensure_bronze_tables(conn, tables)
    for table in tables:
        # Migrate: add columns that may be missing from an older schema
        existing = {row[0] for row in conn.execute(f"DESCRIBE bronze.{table}").fetchall()}
        for col, dtype in [("_season_id", "INTEGER"), ("_fixture_date", "DATE"),
                           ("_league_id", "INTEGER")]:
            if col not in existing:
                conn.execute(f"ALTER TABLE bronze.{table} ADD COLUMN {col} {dtype}")

    # Backfill _league_id on rows ingested before multi-league support.
    # League-scoped deletes during scoped refreshes rely on the
    # tag being complete.  Sources, in order of directness:
    #   date/seasons tables → league_id in their own payload
    #   league table        → its own id
    #   seasonal tables     → _season_id joined to the seasons table
    # Cross-league tables (players, transfers, rivals, reference data) stay
    # NULL by design — their rows do not belong to a single league.
    # Idempotent: the WHERE clauses make re-runs no-ops.
    for table in tables:
        if table == "sportmonks__league":
            conn.execute("UPDATE bronze.sportmonks__league SET _league_id = id WHERE _league_id IS NULL")
        elif table in date_tables or table == "sportmonks__seasons":
            conn.execute(f"""
                UPDATE bronze.{table}
                SET _league_id = CAST(raw_json->>'league_id' AS INTEGER)
                WHERE _league_id IS NULL
            """)
        elif table in seasonal_tables:
            conn.execute(f"""
                UPDATE bronze.{table} t
                SET _league_id = s._league_id
                FROM bronze.sportmonks__seasons s
                WHERE t._league_id IS NULL
                  AND t._season_id = s.id
                  AND s._league_id IS NOT NULL
            """)


def _delete_scope(conn, table, condition="", params=()):
    where = f" WHERE {condition}" if condition else ""
    conn.execute(f"DELETE FROM bronze.{table}{where}", params)


def _rows(records, season_id=None, date_fn=None, league_id=None):
    return [
        (r["id"], json.dumps(r), season_id, date_fn(r) if date_fn else None, league_id)
        for r in records
    ]


def _date_chunks(start: date, end: date, days: int = DATE_CHUNK_DAYS):
    cursor = start
    while cursor <= end:
        yield cursor.isoformat(), min(cursor + timedelta(days=days - 1), end).isoformat()
        cursor += timedelta(days=days)


def _team_ids(conn):
    teams = {row[0] for row in conn.execute(
        "SELECT DISTINCT id FROM bronze.sportmonks__teams WHERE id IS NOT NULL"
    ).fetchall()}
    if not teams:
        raise ValueError("Load Sportmonks teams before refreshing team-scoped data")
    return teams


def _base(entry: dict) -> str:
    return entry.get("base", API_BASE)


def _handle_static(conn, entry: dict) -> int:
    """
    Single paginated call — or one call per league in scope when the path
    contains a {league_id} placeholder (rows are then tagged with their
    league, and a league-scoped run only deletes/reloads its own rows).
    Static tables without the placeholder are cross-league by nature and are
    always fully truncated + reloaded regardless of league scope.
    """
    total = 0
    if "{league_id}" in entry["path"]:
        _delete_scope(conn, entry["table"])
        for league_id in LEAGUE_IDS:
            records = get_paginated(
                entry["path"].format(league_id=league_id), endpoint_params(entry), _base(entry)
            )
            insert_batch(conn, entry["table"], _rows(records, league_id=league_id))
            total += len(records)
    else:
        _delete_scope(conn, entry["table"])
        records = get_paginated(entry["path"], endpoint_params(entry), _base(entry))
        insert_batch(conn, entry["table"], _rows(records))
        total = len(records)
    if not total:
        log.warning("%-46s 0 rows — check endpoint or filter config", entry["table"] + ":")
    log.info("%-46s %d rows", entry["table"] + ":", total)
    return total


def load_table(conn, entry):
    """Dispatch one output with the interval supplied by Bruin."""
    strategy = entry["strategy"]
    if strategy == "static":
        _handle_static(conn, entry)
    elif strategy == "team_based":
        _handle_team_based(conn, entry)
    else:
        start, end = run_dates()
        if strategy == "date_based":
            for from_date, to_date in _date_chunks(start, end, entry.get("chunk_days", DATE_CHUNK_DAYS)):
                _fetch_date_window(conn, entry, from_date, to_date)
        else:
            _handle_season_based(conn, entry, start, end)


def _season_paths(conn, entry, season_id):
    strategy = entry["strategy"]
    if strategy == "season_based":
        return [entry["path"].format(season_id=season_id)]

    entity = "stage" if strategy == "stage_based" else "round"
    parent_ids = conn.execute(
        f"SELECT DISTINCT id FROM bronze.sportmonks__{entity}s WHERE _season_id = ? ORDER BY id",
        [season_id],
    ).fetchall()
    return [entry["path"].format(**{f"{entity}_id": identifier}) for (identifier,) in parent_ids]


def _handle_season_based(conn, entry, start, end):
    seasons = conn.execute(
        """
        SELECT id, _league_id, raw_json->>'name' AS name
        FROM bronze.sportmonks__seasons
        WHERE _league_id IN (SELECT unnest(?))
          AND (raw_json->>'starting_at')::DATE <= ?
          AND (raw_json->>'ending_at')::DATE >= ?
        ORDER BY (raw_json->>'starting_at'), id
        """,
        [LEAGUE_IDS, end, start],
    ).fetchall()
    for season_id, league_id, season_name in seasons:
        records = {}
        for path in _season_paths(conn, entry, season_id):
            for record in get_paginated(path, endpoint_params(entry), _base(entry)):
                records.setdefault(record["id"], record)

        _delete_scope(conn, entry["table"], "_season_id = ?", [season_id])
        rows = _rows(records.values(), season_id=season_id, league_id=league_id)
        insert_batch(conn, entry["table"], rows)
        log.info("%s %s: %d rows", entry["table"], season_name, len(rows))


def _handle_team_based(conn, entry: dict) -> int:
    """Iterate all unique team IDs across every season; deduplicates entities."""
    team_ids = _team_ids(conn)
    date_field = entry.get("date_field")
    _delete_scope(conn, entry["table"])
    rows, seen = [], set()
    for team_id in sorted(team_ids):
        for r in get_paginated(
            entry["path"].format(team_id=team_id),
            endpoint_params(entry),
            _base(entry),
        ):
            if r["id"] not in seen:
                seen.add(r["id"])
                # league left NULL — a team (and its transfers/rivals) is not
                # bound to a single league.  date_field is stamped when the
                # same table is also loaded by date window incrementally, so
                # those deletes can match the rows this backfill wrote.
                row_date = ((r.get(date_field) or "")[:10] or None) if date_field else None
                rows.append((r["id"], json.dumps(r), None, row_date, None))
    insert_batch(conn, entry["table"], rows)
    log.info("%-46s %d rows (%d teams)", entry["table"] + ":", len(rows), len(team_ids))
    return len(rows)



def _fetch_date_window(conn, entry: dict, from_date: str, to_date: str) -> int:
    """
    Fetch one date window and upsert.  Behaviour is controlled by optional
    manifest keys:
      league_filter (bool, default True)  — keep only records whose league_id
                                            is in the run's league scope
      team_filter   (bool, default False) — keep only records touching an
                                            in-scope team, either side of the
                                            move (for endpoints that are global
                                            and carry no league_id, e.g.
                                            transfers)
      date_field    (str, default "starting_at") — field to store as _fixture_date
    """
    team_filter = entry.get("team_filter", False)
    team_ids = _team_ids(conn) if team_filter else set()
    records = get_paginated(
        entry["path"].format(from_date=from_date, to_date=to_date),
        endpoint_params(entry),
        _base(entry),
    )

    league_filter = entry.get("league_filter", True)
    date_field    = entry.get("date_field", "starting_at")

    if league_filter:
        kept = [f for f in records if f.get("league_id") in LEAGUE_IDS]
    else:
        kept = records
    if team_filter:
        kept = [f for f in kept
                if f.get("from_team_id") in team_ids or f.get("to_team_id") in team_ids]

    rows = {}
    for record in kept:
        identifier = record["id"]
        row = (identifier, json.dumps(record), record.get("season_id"),
               (record.get(date_field) or "")[:10] or None, record.get("league_id"))
        if rows.setdefault(identifier, row) != row:
            raise ValueError(f"Conflicting Sportmonks records for ID {identifier}")
    # A returned ID may already exist under an earlier date after a reschedule.
    _delete_scope(conn, entry["table"], "_fixture_date BETWEEN ? AND ? OR id IN (SELECT unnest(?::BIGINT[]))",
                  [from_date, to_date, list(rows)])
    rows = list(rows.values())
    insert_batch(conn, entry["table"], rows)
    filtered = len(records) - len(kept)
    if team_filter:
        log.info("%-46s %s → %s  %d rows (%d out-of-scope filtered)",
                 entry["table"] + ":", from_date, to_date, len(rows), filtered)
    elif league_filter:
        log.info("%-46s %s → %s  %d rows (%d other-league filtered)",
                 entry["table"] + ":", from_date, to_date, len(rows), filtered)
    else:
        log.info("%-46s %s → %s  %d rows",
                 entry["table"] + ":", from_date, to_date, len(rows))
    return len(rows)
