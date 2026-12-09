import os

API_BASE      = "https://api.sportmonks.com/v3/football"
CORE_API_BASE = "https://api.sportmonks.com/v3/core"

# Leagues in scope — both included on the current free plan:
#   271 = Danish Superliga, 501 = Scottish Premiership
# (play-off competitions 1659 / 513 are deliberately excluded)
LEAGUE_IDS        = [271, 501]
FIRST_SEASON_YEAR = 2010
MAX_RETRIES       = 8
REQUEST_TIMEOUT   = 120  # seconds per HTTP request
PER_PAGE          = 25   # the API silently caps page size at 25 — asking for more
                         # just wastes the request budget below
DATE_CHUNK_DAYS   = 90   # stay under the ~100-day API window limit
API_CALL_DELAY    = 0.3  # seconds between every API request

# ── Rate limiting ──────────────────────────────────────────────────────────────
# The budget is 180 requests per entity type (Player, Fixture, Type, …) per
# wall-clock hour, and every response reports that entity's remaining count.
# (/my/usage reports in 5-minute buckets, but `remaining` accumulates across
# them and only resets on the hour — the buckets are reporting granularity,
# not the window.)  Spending the budget locks the entity out for the rest of
# the hour, so api.py stops RATE_LIMIT_FLOOR short and waits for the reset.
#
# /players is the one endpoint that cannot fit in a single hour: 5.9k players
# at 25 per page is ~236 requests against a budget of 180, so the fetch
# deliberately spans two hourly windows.
RATE_WINDOW_SECONDS  = 3600
RATE_LIMIT_FLOOR     = 3
MAX_RATE_LIMIT_WAITS = 3    # hour-long waits tolerated per request before giving up
INCREMENTAL_DAYS_BACK    = int(os.environ.get("INCREMENTAL_DAYS_BACK", 7))
INCREMENTAL_DAYS_FORWARD = 60

_PROJECT_ROOT   = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
DEFAULT_DB_PATH = os.path.join(_PROJECT_ROOT, "superligaen_dev.duckdb")

# ── Free-plan blocked endpoints (return HTTP 403) ──────────────────────────────
# Do not add these to the manifest — they will always fail on the current plan:
#   trends, xGFixture, pressure, expectedLineups, premiumOdds, inplayOdds,
#   highlights, predictions, ballCoordinates, prematchNews, postmatchNews
#
# API quirks to keep in mind when extending the manifest:
#   - Pagination: per_page is capped at 25; API returns HTTP 400 past the last
#     page (not a real error — api.py treats it as the stop signal)
#   - Fixture date-range endpoint: max ~100 days per window → use 90-day chunks
#   - Fixture date-range endpoint: ignores the leagueIds query param →
#     filter client-side on league_id ∈ LEAGUE_IDS
