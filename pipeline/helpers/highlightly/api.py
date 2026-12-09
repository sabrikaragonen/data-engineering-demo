"""
Highlightly API client.

Everything the pipeline fetches goes through get(). The client owns the daily
call budget: the API reports what is left on every response, so the budget is
read from the source of truth rather than counted locally and hoped for.
"""

import logging
import os
import time

import requests

from .config import (
    API_BASE,
    API_CALL_DELAY,
    BUDGET_RESERVE,
    DAILY_CALL_BUDGET,
    MAX_RETRIES,
    REQUEST_TIMEOUT,
)

log = logging.getLogger(__name__)

_API_KEY: str | None = None

# Best known remaining quota. Seeded optimistically and corrected by the first
# response; every later call trusts the header over the local estimate.
_remaining: int | None = None


class BudgetExhausted(RuntimeError):
    """The provider cannot complete the requested interval within its limits."""


def _headers() -> dict:
    global _API_KEY
    if _API_KEY is None:
        _API_KEY = os.environ["HIGHLIGHTLY_API_KEY"]
    return {"x-rapidapi-key": _API_KEY, "User-Agent": "data-engineering-demo"}


def _remaining_quota() -> int:
    if _remaining is None:
        return int(os.getenv("HIGHLIGHTLY_DAILY_BUDGET", DAILY_CALL_BUDGET))
    return _remaining


def budget_left() -> int:
    """Callable calls remaining before the reserve floor."""
    return max(0, _remaining_quota() - BUDGET_RESERVE)


def _record_quota(response) -> None:
    global _remaining
    raw = response.headers.get("x-ratelimit-requests-remaining")
    try:
        _remaining = int(raw)
    except (TypeError, ValueError):
        _remaining = _remaining_quota() - 1



def get(path: str, params: dict = None) -> dict | list:
    """
    One GET against the API, with retries. Raises BudgetExhausted rather than
    burning the last of the daily quota, so a caller can stop cleanly and
    resume tomorrow.
    """
    if budget_left() <= 0:
        raise BudgetExhausted(f"daily quota spent (remaining={_remaining_quota()})")

    url = f"{API_BASE}{path}"
    for attempt in range(MAX_RETRIES):
        try:
            r = requests.get(url, headers=_headers(), params=params or {},
                             timeout=REQUEST_TIMEOUT)
        except requests.RequestException as exc:
            log.warning("Request error (attempt %d/%d): %s", attempt + 1, MAX_RETRIES, exc)
            time.sleep(min(5 * 2 ** attempt, 60))
            continue

        _record_quota(r)

        if r.status_code == 429:
            try:
                retry_after = int(r.headers.get("Retry-After", "0"))
            except ValueError:
                retry_after = 0
            if 0 < retry_after <= 60 and budget_left() > 0 and attempt < MAX_RETRIES - 1:
                log.warning("Rate limited on %s — retrying in %ss", path, retry_after)
                time.sleep(retry_after)
                continue
            raise BudgetExhausted(f"Highlightly returned HTTP 429 on {path}")
        if r.status_code >= 500:
            wait = min(5 * 2 ** attempt, 60)
            log.warning("Server error %d — sleeping %ds (attempt %d/%d)",
                        r.status_code, wait, attempt + 1, MAX_RETRIES)
            time.sleep(wait)
            continue

        r.raise_for_status()
        time.sleep(API_CALL_DELAY)
        return r.json()

    raise RuntimeError(f"Max retries ({MAX_RETRIES}) exceeded for {url}")


def response_rows(payload) -> list:
    """
    List endpoints answer {data, plan, pagination}; /matches/{id} answers a bare
    list. Normalise both to a list of records.
    """
    if isinstance(payload, dict):
        data = payload.get("data")
        if data is None:
            return [payload]
        return data if isinstance(data, list) else [data]
    return payload or []
