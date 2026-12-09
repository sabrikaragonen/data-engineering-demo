"""
Metadata-driven ingestion engine for Sportmonks v3 bronze layer.

Dispatches an asset’s endpoint configuration to the appropriate strategy handler.

Every table is loaded on every run (full and incremental).  The delete strategy
in the manifest — not the run mode — controls the refresh granularity:

  global      → full truncate + reload the entire table
  seasonal    → delete current season rows, reload; prior seasons untouched
  date_window → delete rolling window rows, reload; other dates untouched

The only behavioural difference between modes is scope for seasonal / date entries:
  full        → seasonal entries cover ALL in-scope seasons;
                date_based iterates 90-day chunks across every season's range
  incremental → seasonal entries cover CURRENT season only;
                date_based uses a rolling -7 / +60 day window around today

Strategy handlers
-----------------
static              → single paginated call
seasons_from_league → bootstrap: extracts seasons[] from league JSON;
                      populates ctx.all_seasons + ctx.current_seasons
season_based        → iterate each season_id (scope depends on mode)
stage_based         → iterate each stage_id per season
round_based         → iterate each round_id per season
team_based          → iterate ALL historical team IDs (current load + DB);
                      always covers every team regardless of run mode
pair_based          → every unique (team1_id, team2_id) combination (H2H)
date_based          → season-range chunks (full) or rolling window (incremental)
"""

import json
import logging
from datetime import date, timedelta

import duckdb
import requests

from .api import endpoint_params, get_paginated
from .config import (
    API_BASE,
    DATE_CHUNK_DAYS,
    endpoint_manifest,
    FIRST_SEASON_YEAR,
    INCREMENTAL_DAYS_BACK,
    INCREMENTAL_DAYS_FORWARD,
    LEAGUE_IDS,
)
from ..bronze_schema import ensure_bronze_tables, insert_batch
from ..warehouse_connection import ingestion_connection, require_key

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


def _delete_scope(conn, table, condition="", params=(), league_ids=None):
    filters = [condition] if condition else []
    params = list(params)
    if league_ids:
        filters.append("_league_id IN (" + ",".join("?" for _ in league_ids) + ")")
        params.extend(league_ids)
    where = " WHERE " + " AND ".join(filters) if filters else ""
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


def _merged_season_ranges(seasons: list) -> list:
    """
    Collapse the seasons' [starting_at, ending_at] ranges into a minimal set of
    non-overlapping intervals.  With multiple leagues running in parallel
    (Danish and Scottish seasons overlap almost entirely), this ensures each
    calendar window is fetched from the date-range endpoint exactly once.
    Gaps between intervals (summer breaks) are preserved, not spanned.
    """
    ranges = sorted(
        (date.fromisoformat(s["starting_at"]), date.fromisoformat(s["ending_at"]))
        for s in seasons
    )
    merged = []
    for start, end in ranges:
        if merged and start <= merged[-1][1] + timedelta(days=1):
            merged[-1] = (merged[-1][0], max(merged[-1][1], end))
        else:
            merged.append((start, end))
    return merged


def _all_team_ids(team_map: dict) -> set:
    return {t["id"] for teams in team_map.values() for t in teams}


def _ensure_team_ids(conn, ctx) -> set:
    """
    Team ids for entries that iterate or filter by team.

    Normally seeded when the `teams` entry runs, but a scoped run (--tables
    sportmonks__transfers) skips that entry, which would leave the set empty —
    silently iterating no teams, or filtering every record away. Fall back to
    whatever the DB already knows.
    """
    if not ctx.all_team_ids:
        ctx.all_team_ids = _resolve_all_team_ids(conn, ctx.team_map)
    return ctx.all_team_ids


def _resolve_all_team_ids(conn, team_map: dict) -> set:
    """
    Return the union of team IDs from team_map (just-loaded seasons) and every
    row already stored in bronze.sportmonks__teams (from previous runs).
    This ensures that in incremental mode — where team_map only contains the
    current season — team_based loaders still cover all historical teams and
    don't wipe prior-season data from coaches / transfers / rivals / h2h.
    """
    ids = _all_team_ids(team_map)
    try:
        rows = conn.execute(
            "SELECT DISTINCT id FROM bronze.sportmonks__teams"
        ).fetchall()
        ids |= {row[0] for row in rows}
    except duckdb.CatalogException:
        pass  # table not yet created on the very first run
    return ids





def _base(entry: dict) -> str:
    return entry.get("base", API_BASE)


# ── Context ────────────────────────────────────────────────────────────────────

class _Context:
    """Runtime state built up as the engine walks the manifest in order."""
    def __init__(self, leagues: list = None, seasons: list = None):
        self.league_scope: list = leagues or LEAGUE_IDS
        # True when the run covers only a subset of the configured leagues —
        # deletes on league-tagged tables must then be league-scoped so the
        # out-of-scope leagues' rows survive the run.
        self.league_subset: bool = set(self.league_scope) != set(LEAGUE_IDS)
        self.season_scope: set = set(seasons) if seasons else None  # season names
        self.all_seasons: list = []      # iterated seasons (>= FIRST_SEASON_YEAR, in scope)
        self.current_seasons: list = []  # one current season PER league (is_current or latest)
        self.season_league: dict = {}    # {season_id: league_id}
        self.stage_map: dict = {}        # {season_id: [stage, ...]}
        self.round_map: dict = {}        # {season_id: [round, ...]}
        self.team_map: dict = {}         # {season_id: [team, ...]}  (mode-scoped)
        self.all_team_ids: set = set()   # ALL historical team IDs (DB + current load)

    def league_delete_scope(self) -> list:
        """League ids to constrain deletes to — None means unscoped (all)."""
        return self.league_scope if self.league_subset else None


# ── Strategy handlers ──────────────────────────────────────────────────────────

def _handle_static(conn, entry: dict, ctx: _Context) -> int:
    """
    Single paginated call — or one call per league in scope when the path
    contains a {league_id} placeholder (rows are then tagged with their
    league, and a league-scoped run only deletes/reloads its own rows).
    Static tables without the placeholder are cross-league by nature and are
    always fully truncated + reloaded regardless of league scope.
    """
    total = 0
    if "{league_id}" in entry["path"]:
        _delete_scope(conn, entry["table"], league_ids=ctx.league_delete_scope())
        for league_id in ctx.league_scope:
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


def _season_context(ctx, league_id, seasons):
    ctx.season_league.update({season["id"]: league_id for season in seasons})
    scoped = [season for season in seasons if not ctx.season_scope or season["name"] in ctx.season_scope]
    current = [season for season in scoped if season.get("is_current")]
    if seasons and not current and not ctx.season_scope:
        current = [max(seasons, key=lambda season: season["starting_at"])]
    ctx.all_seasons.extend(scoped)
    ctx.current_seasons.extend(current)


def _handle_seasons_from_league(conn, entry: dict, ctx: _Context):
    """Derive the season catalog from the raw league payload during manual backfills."""
    payloads = {}
    for league_id in ctx.league_scope:
        result = conn.execute(
            "SELECT raw_json FROM bronze.sportmonks__league WHERE _league_id = ?",
            [league_id],
        ).fetchone()
        if not result:
            raise ValueError(f"No Sportmonks league payload for {league_id}; run the league loader first")
        payloads[league_id] = json.loads(result[0])["seasons"]

    _delete_scope(conn, entry["table"], league_ids=ctx.league_delete_scope())
    for league_id, raw in payloads.items():
        seasons = sorted(
            (season for season in raw if int(season["name"][:4]) >= FIRST_SEASON_YEAR),
            key=lambda season: season["starting_at"],
        )
        insert_batch(conn, entry["table"], _rows(seasons, league_id=league_id))
        _season_context(ctx, league_id, seasons)
        log.info("League %d: %d seasons written", league_id, len(seasons))
    ctx.all_seasons.sort(key=lambda season: season["starting_at"])


def load_table(conn, entry, mode):
    """Load one output using the upstream bronze tables as iteration state."""
    ctx = _Context()
    strategy = entry["strategy"]
    if strategy in {"season_based", "stage_based", "round_based"} or (strategy == "date_based" and mode == "full"):
        for league_id in ctx.league_scope:
            rows = conn.execute(
                "SELECT raw_json FROM bronze.sportmonks__seasons WHERE _league_id = ? ORDER BY raw_json->>'starting_at'",
                [league_id],
            ).fetchall()
            if not rows:
                raise ValueError(f"No Sportmonks seasons for league {league_id}; run the seasons asset first")
            _season_context(ctx, league_id, [json.loads(raw) for (raw,) in rows])
        ctx.all_seasons.sort(key=lambda season: season["starting_at"])

    if strategy in {"stage_based", "round_based"}:
        parent, season_map = (
            ("sportmonks__stages", ctx.stage_map) if strategy == "stage_based"
            else ("sportmonks__rounds", ctx.round_map)
        )
        for season_id, identifier in conn.execute(f"SELECT DISTINCT _season_id, id FROM bronze.{parent}").fetchall():
            season_map.setdefault(season_id, []).append({"id": identifier})

    _dispatch(conn, entry, ctx, mode)


def _season_paths(entry, season_id, ctx):
    strategy = entry["strategy"]
    if strategy == "season_based":
        return [entry["path"].format(season_id=season_id)]

    if strategy == "stage_based":
        entity, stored = "stage", ctx.stage_map
    else:
        entity, stored = "round", ctx.round_map
    parents = stored.get(season_id)
    if not parents:
        parents = get_paginated(f"/{entity}s/seasons/{season_id}", base=API_BASE)
    return [entry["path"].format(**{f"{entity}_id": parent["id"]}) for parent in parents]


def _handle_season_based(conn, entry, seasons, ctx):
    by_season = {}
    for season in seasons:
        season_id = season["id"]
        records = {}
        for path in _season_paths(entry, season_id, ctx):
            for record in get_paginated(path, endpoint_params(entry), _base(entry)):
                records.setdefault(record["id"], record)

        # Replace the selected season even when a successful response is empty.
        _delete_scope(conn, entry["table"], "_season_id = ?", [season_id])
        rows = _rows(records.values(), season_id=season_id, league_id=ctx.season_league[season_id])
        insert_batch(conn, entry["table"], rows)
        by_season[season_id] = list(records.values())
        log.info("%-46s %-12s %d rows", entry["table"] + ":", season["name"], len(rows))
    return by_season


def _handle_team_based(conn, entry: dict, ctx: _Context) -> int:
    """Iterate all unique team IDs across every season; deduplicates entities."""
    team_ids = _ensure_team_ids(conn, ctx)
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



def _fetch_date_window(conn, entry: dict, ctx: _Context,
                       from_date: str, to_date: str) -> int:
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
    Returns 400 from the API if the window is empty — treated as zero rows.
    """
    try:
        records = get_paginated(
            entry["path"].format(from_date=from_date, to_date=to_date),
            endpoint_params(entry),
            _base(entry),
        )
    except requests.HTTPError as exc:
        if exc.response is not None and exc.response.status_code in (400, 422):
            # 400: paged past last page (normal stop signal)
            # 422: API rejects the date range (e.g. transfers endpoint has limited history)
            if exc.response.status_code == 422:
                log.warning("%-46s %s → %s  skipped (422 — date range not supported by API)",
                            entry["table"] + ":", from_date, to_date)
            return 0
        raise

    league_filter = entry.get("league_filter", True)
    team_filter   = entry.get("team_filter", False)
    date_field    = entry.get("date_field", "starting_at")

    if league_filter:
        kept = [f for f in records if f.get("league_id") in ctx.league_scope]
    else:
        kept = records
    if team_filter:
        team_ids = _ensure_team_ids(conn, ctx)
        kept = [f for f in kept
                if f.get("from_team_id") in team_ids or f.get("to_team_id") in team_ids]

    rows = [
        (f["id"], json.dumps(f), f.get("season_id"),
         (f.get(date_field) or "")[:10] or None,
         f.get("league_id"))
        for f in kept
    ]
    _delete_scope(conn, entry["table"], "_fixture_date BETWEEN ? AND ?",
                  [from_date, to_date], ctx.league_delete_scope())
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


def _handle_date_based_full(conn, entry: dict, ctx: _Context) -> int:
    """
    Full load: iterate 90-day chunks across the merged season date ranges.
    Ranges are merged across all leagues (see _merged_season_ranges) — each
    window returns every league's records in one call and is filtered
    client-side, so per-league iteration would only duplicate API traffic.
    """
    total = 0
    for start, end in _merged_season_ranges(ctx.all_seasons):
        for from_date, to_date in _date_chunks(start, end):
            total += _fetch_date_window(conn, entry, ctx, from_date, to_date)
    log.info("%-46s full load complete: %d rows", entry["table"] + ":", total)
    return total


def _handle_date_based_incremental(conn, entry: dict, ctx: _Context) -> int:
    """Incremental load: delete-and-reload a rolling past+future window."""
    days_back    = entry.get("days_back",    INCREMENTAL_DAYS_BACK)
    days_forward = entry.get("days_forward", INCREMENTAL_DAYS_FORWARD)
    from_date = (date.today() - timedelta(days=days_back)).isoformat()
    to_date   = (date.today() + timedelta(days=days_forward)).isoformat()
    n = _fetch_date_window(conn, entry, ctx, from_date, to_date)
    log.info("%-46s incremental: %d rows (%s → %s)",
             entry["table"] + ":", n, from_date, to_date)
    return n


# ── Dispatch ───────────────────────────────────────────────────────────────────

def _dispatch(conn, entry: dict, ctx: _Context, mode: str) -> None:
    strategy = entry["strategy"]
    # Seasonal entries use all seasons in full mode, current season(s) in incremental
    seasons = ctx.all_seasons if mode == "full" else ctx.current_seasons

    if strategy == "static":
        _handle_static(conn, entry, ctx)

    elif strategy == "seasons_from_league":
        _handle_seasons_from_league(conn, entry, ctx)

    elif strategy in {"season_based", "stage_based", "round_based"}:
        result = _handle_season_based(conn, entry, seasons, ctx)
        # Update context maps for entries that drive downstream iteration
        key = entry.get("context_key")
        if key == "stage_map":
            ctx.stage_map.update(result)
        elif key == "round_map":
            ctx.round_map.update(result)
        elif key == "team_map":
            ctx.team_map.update(result)
            # Supplement with every team ID ever stored in the DB so that
            # team_based entries (coaches, transfers, rivals, h2h) cover all
            # historical teams even when running in incremental mode.
            ctx.all_team_ids = _resolve_all_team_ids(conn, ctx.team_map)

    elif strategy == "team_based":
        _handle_team_based(conn, entry, ctx)

    elif strategy == "date_based":
        if mode == "full":
            _handle_date_based_full(conn, entry, ctx)
        else:
            _handle_date_based_incremental(conn, entry, ctx)

    else:
        log.warning("Unknown strategy %r for %s — skipped", strategy, entry["table"])


# ── Public entry points ────────────────────────────────────────────────────────

_VALID_STRATEGIES = {
    "static", "seasons_from_league", "season_based", "stage_based",
    "round_based", "team_based", "pair_based", "date_based",
}
_REQUIRED_KEYS = {"table", "path", "strategy", "delete", "includes"}

def _validate_manifest(entries) -> None:
    errors = []
    for i, entry in enumerate(entries):
        missing = _REQUIRED_KEYS - entry.keys()
        if missing:
            errors.append(f"entry[{i}] ({entry.get('table', '?')}): missing keys {missing}")
        if entry.get("strategy") not in _VALID_STRATEGIES:
            errors.append(f"entry[{i}] ({entry.get('table', '?')}): unknown strategy {entry.get('strategy')!r}")
    if errors:
        raise ValueError("ENDPOINT_MANIFEST validation failed:\n" + "\n".join(errors))


def run(conn, mode: str = "incremental", tables: set = None,
        leagues: list = None, seasons: list = None) -> None:
    """
    Execute the ingestion pipeline driven by ENDPOINT_MANIFEST.

    mode "full"        — all seasons iterated for seasonal tables;
                         full season-range chunks for fixtures
    mode "incremental" — current season only for seasonal tables;
                         rolling -7 / +60 day window for fixtures
    tables             — optional set of table names to restrict the run to;
                         if None, all manifest entries for the given mode are run
    leagues            — optional list of league ids to scope the run to (must
                         be a subset of LEAGUE_IDS).  Deletes on league-tagged
                         tables are then league-scoped; cross-league tables
                         (players, transfers, rivals, reference data) are still
                         refreshed in full.
    seasons            — optional list of season names (e.g. "2015/2016") to
                         restrict seasonal / fixture iteration to.  Intended
                         for --mode full backfills; bronze season storage stays
                         complete regardless.
    """
    if mode not in ("full", "incremental"):
        raise ValueError(f"mode must be 'full' or 'incremental', got {mode!r}")
    if leagues:
        unknown = set(leagues) - set(LEAGUE_IDS)
        if unknown:
            raise ValueError(f"unknown league ids {sorted(unknown)} — "
                             f"configured leagues: {LEAGUE_IDS}")

    entries = list(endpoint_manifest())
    _validate_manifest(entries)
    log.info("=== %s LOAD START ===", mode.upper())
    if leagues:
        log.info("league scope: %s", leagues)
    if seasons:
        log.info("season scope: %s", seasons)

    ctx = _Context(leagues=leagues, seasons=seasons)
    active = [e for e in entries if mode in e.get("modes", ["full"])]
    if tables:
        active = [e for e in active if e["table"] in tables]

    for entry in active:
        try:
            _dispatch(conn, entry, ctx, mode)
        except Exception as exc:
            log.error("FAILED  %s  (%s): %s", entry["table"], entry["strategy"], exc)
            raise

    log.info("=== %s LOAD COMPLETE ===", mode.upper())



def refresh_asset(endpoint, *, full_endpoint=None):
    """Run one Bruin asset with the common scoped refresh transaction."""
    with ingestion_connection() as (warehouse, live, full):
        con = warehouse.client
        entries = (endpoint, full_endpoint) if full_endpoint else (endpoint,)
        prepare_tables(con, entries)
        if not live:
            return

        require_key("SPORTMONKS_API_KEY")
        entry = full_endpoint if full and full_endpoint else endpoint
        con.execute("BEGIN TRANSACTION")
        try:
            load_table(con, entry, "full" if full else "incremental")
            con.execute("COMMIT")
        except BaseException:
            con.execute("ROLLBACK")
            raise
