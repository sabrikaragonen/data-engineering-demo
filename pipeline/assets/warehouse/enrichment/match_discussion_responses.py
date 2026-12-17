""" @bruin
name: enrichment.match_discussion_responses
image: python:3.12
secrets:
  - key: warehouse
depends:
  - gold.dim_match_result
  - gold.dim_persona
  - gold.dim_team_side
  - gold.fct_player_appearances
  - gold.fct_team_matches
@bruin """

import argparse
import json
import logging
import os
import time
from datetime import datetime, timezone

import duckdb
from groq import Groq
from dotenv import load_dotenv

from pipeline.helpers.table_migration import create_with_history
from pipeline.helpers.warehouse_connection import current_database, ingestion_connection, transaction

load_dotenv()

logging.basicConfig(level=logging.INFO, format="%(asctime)s [%(levelname)s] %(message)s")
log = logging.getLogger(__name__)

DB_DEFAULT = "superligaen"

# Replaces llama-3.3-70b-versatile, decommissioned by Groq on 2026-08-16.
# The gold fact drops any response that does not parse as JSON, so a model that
# writes its reasoning into the message content (qwen3.6-27b does) empties the Fan
# Forum silently rather than failing loudly. gpt-oss-120b keeps reasoning in a
# separate field, so the content stays a clean JSON array.
GROQ_MODEL = "openai/gpt-oss-120b"

# Discussions are generated for the Danish Superliga only. The gold layer now
# holds multiple leagues, and d.season / round numbers collide across leagues —
# every match-selection query below must stay pinned to this league.
LEAGUE_FILTER = (
    "f.league_sk = (SELECT league_sk FROM {db}.gold.dim_league WHERE league_id = 271 AND _source = 'sportmonks')"
)

CREATE_SQL = """
CREATE TABLE IF NOT EXISTS {db}.enrichment.match_discussion_responses (
    match_id     INTEGER,
    season       VARCHAR,
    round_number INTEGER,
    match_name   VARCHAR,
    raw_response VARCHAR,
    generated_at TIMESTAMP
)
"""

PLAYER_QUERY = """
SELECT
    ts.team_side,
    t.team_name,
    p.player_name,
    pa.goals_scored,
    pa.assists,
    pa.own_goals,
    pa.yellow_cards,
    pa.yellow_red_cards,
    pa.red_cards,
    pa.shots_total,
    pa.shots_on_target,
    pa.key_passes,
    pa.big_chances_created,
    pa.rating,
    pa.saves,
    pa.minutes_played
FROM {db}.gold.fct_player_appearances pa
JOIN {db}.gold.dim_match     m  ON m.match_sk      = pa.match_sk
JOIN {db}.gold.dim_player    p  ON p.player_sk     = pa.player_sk
JOIN {db}.gold.dim_team      t  ON t.team_sk       = pa.team_sk
JOIN {db}.gold.dim_team_side ts ON ts.team_side_sk = pa.team_side_sk
WHERE m.match_id = ? AND m._source = 'sportmonks'
  AND pa.minutes_played > 0
ORDER BY ts.team_side, pa.goals_scored DESC NULLS LAST, pa.rating DESC NULLS LAST
"""

ALL_ROUNDS_SQL = """
SELECT DISTINCT m.match_round_number::INTEGER
FROM {db}.gold.fct_team_matches f
JOIN {db}.gold.dim_match        m  ON m.match_sk         = f.match_sk
JOIN {db}.gold.dim_date         d  ON d.date_sk          = f.date_sk
JOIN {db}.gold.dim_match_result mr ON mr.match_result_sk = f.match_result_sk
WHERE d.season = ?
  AND mr.match_result IN ('Win', 'Draw', 'Loss')
  AND {league_filter}
ORDER BY 1
"""

LATEST_ROUND_SQL = """
SELECT MAX(m.match_round_number::INTEGER)
FROM {db}.gold.fct_team_matches f
JOIN {db}.gold.dim_match        m  ON m.match_sk         = f.match_sk
JOIN {db}.gold.dim_date         d  ON d.date_sk          = f.date_sk
JOIN {db}.gold.dim_match_result mr ON mr.match_result_sk = f.match_result_sk
WHERE d.season = ?
  AND mr.match_result IN ('Win', 'Draw', 'Loss')
  AND {league_filter}
"""

MATCH_QUERY = """
WITH player_stats AS (
    SELECT
        match_sk,
        team_sk,
        SUM(shots_total)         AS total_shots,
        SUM(shots_on_target)     AS shots_on_goal,
        SUM(big_chances_created) AS big_chances,
        SUM(woodwork_hits)       AS woodwork_hits
    FROM {db}.gold.fct_player_appearances
    GROUP BY match_sk, team_sk
)
SELECT
    m.match_id,
    m.match_name,
    m.match_result                                                          AS score,
    m.match_round_type                                                      AS phase,
    d.date::VARCHAR                                                         AS match_date,
    d.day_name,
    m.kick_off_time,
    dt.period_of_day,
    m.match_round_name,
    MAX(CASE WHEN ts.team_side = 'Home' THEN t.team_name        END)        AS home_team,
    MAX(CASE WHEN ts.team_side = 'Home' THEN f.goals_scored     END)        AS home_goals,
    MAX(CASE WHEN ts.team_side = 'Home' THEN f.goals_ht_scored  END)        AS home_ht_goals,
    MAX(CASE WHEN ts.team_side = 'Home' THEN f.ball_possession_pct END)     AS home_possession,
    MAX(CASE WHEN ts.team_side = 'Home' THEN ps.total_shots      END)       AS home_shots,
    MAX(CASE WHEN ts.team_side = 'Home' THEN ps.shots_on_goal    END)       AS home_sog,
    MAX(CASE WHEN ts.team_side = 'Home' THEN ps.big_chances      END)       AS home_big_chances,
    MAX(CASE WHEN ts.team_side = 'Home' THEN ps.woodwork_hits   END)       AS home_woodwork,
    MAX(CASE WHEN ts.team_side = 'Home' THEN f.corner_kicks     END)        AS home_corners,
    MAX(CASE WHEN ts.team_side = 'Home' THEN f.yellow_cards     END)        AS home_yc,
    MAX(CASE WHEN ts.team_side = 'Home' THEN f.red_cards        END)        AS home_rc,
    MAX(CASE WHEN ts.team_side = 'Home' THEN df.formation       END)        AS home_formation,
    MAX(CASE WHEN ts.team_side = 'Home' THEN dc.coach_name      END)        AS home_coach,
    MAX(CASE WHEN ts.team_side = 'Away' THEN t.team_name        END)        AS away_team,
    MAX(CASE WHEN ts.team_side = 'Away' THEN f.goals_scored     END)        AS away_goals,
    MAX(CASE WHEN ts.team_side = 'Away' THEN f.goals_ht_scored  END)        AS away_ht_goals,
    MAX(CASE WHEN ts.team_side = 'Away' THEN f.ball_possession_pct END)     AS away_possession,
    MAX(CASE WHEN ts.team_side = 'Away' THEN ps.total_shots      END)       AS away_shots,
    MAX(CASE WHEN ts.team_side = 'Away' THEN ps.shots_on_goal    END)       AS away_sog,
    MAX(CASE WHEN ts.team_side = 'Away' THEN ps.big_chances      END)       AS away_big_chances,
    MAX(CASE WHEN ts.team_side = 'Away' THEN ps.woodwork_hits   END)       AS away_woodwork,
    MAX(CASE WHEN ts.team_side = 'Away' THEN f.corner_kicks     END)        AS away_corners,
    MAX(CASE WHEN ts.team_side = 'Away' THEN f.yellow_cards     END)        AS away_yc,
    MAX(CASE WHEN ts.team_side = 'Away' THEN f.red_cards        END)        AS away_rc,
    MAX(CASE WHEN ts.team_side = 'Away' THEN df.formation       END)        AS away_formation,
    MAX(CASE WHEN ts.team_side = 'Away' THEN dc.coach_name      END)        AS away_coach,
    MAX(ref.referee_common_name)                                            AS referee,
    MAX(st.stadium_name)                                                    AS stadium
FROM {db}.gold.fct_team_matches     f
JOIN {db}.gold.dim_match            m   ON m.match_sk         = f.match_sk
JOIN {db}.gold.dim_date             d   ON d.date_sk          = f.date_sk
JOIN {db}.gold.dim_team             t   ON t.team_sk          = f.team_sk
JOIN {db}.gold.dim_time             dt  ON dt.time_sk         = f.time_sk
JOIN {db}.gold.dim_team_side        ts  ON ts.team_side_sk    = f.team_side_sk
JOIN {db}.gold.dim_match_result     mr  ON mr.match_result_sk = f.match_result_sk
JOIN {db}.gold.dim_formation        df  ON df.formation_sk    = f.formation_sk
JOIN {db}.gold.dim_coach            dc  ON dc.coach_sk        = f.coach_sk
JOIN {db}.gold.dim_referee          ref ON ref.referee_sk     = f.referee_sk
JOIN {db}.gold.dim_stadium          st  ON st.stadium_sk      = f.stadium_sk
LEFT JOIN player_stats              ps  ON ps.match_sk        = f.match_sk
                                       AND ps.team_sk         = f.team_sk
WHERE d.season = ?
  AND m.match_round_number::INTEGER = ?
  AND mr.match_result IN ('Win', 'Draw', 'Loss')
  AND {league_filter}
GROUP BY
    m.match_id, m.match_name, m.match_result, m.match_round_type,
    d.date, d.day_name, m.kick_off_time, dt.period_of_day, m.match_round_name
ORDER BY m.match_name
"""


def load_personas(con, db: str) -> list[dict]:
    rows = con.execute(f"""
        SELECT persona_name, sort_order, bio
        FROM {db}.gold.dim_persona
        WHERE is_active = true
        ORDER BY sort_order
    """).fetchall()
    return [
        {"name": r[0], "sort_order": r[1], "bio": r[2]}
        for r in rows
    ]


def build_player_context(players: list[dict]) -> str:
    home = [p for p in players if p["team_side"] == "Home"]
    away = [p for p in players if p["team_side"] == "Away"]
    home_name = home[0]["team_name"] if home else "Home"
    away_name = away[0]["team_name"] if away else "Away"

    def goal_events(side):
        parts = []
        for p in side:
            tags = []
            if p["goals_scored"]:
                tags.append(f"{p['goals_scored']}G")
            if p["assists"]:
                tags.append(f"{p['assists']}A")
            if p["own_goals"]:
                tags.append(f"{p['own_goals']} OG")
            if tags:
                parts.append(f"{p['player_name']} ({', '.join(tags)})")
        return ", ".join(parts) if parts else "—"

    def card_events(side):
        parts = []
        for p in side:
            tags = []
            if p["yellow_cards"]:
                tags.append("YC")
            if p["yellow_red_cards"]:
                tags.append("2YC/RC")
            if p["red_cards"]:
                tags.append("RC")
            if tags:
                parts.append(f"{p['player_name']} ({', '.join(tags)})")
        return ", ".join(parts) if parts else "—"

    def top_performer(side):
        outfield = [p for p in side if not p["saves"]]
        if not outfield:
            return "—"
        best = max(outfield, key=lambda p: p["rating"] or 0)
        stats = []
        if best["rating"]:
            stats.append(f"rating {best['rating']:.1f}")
        if best["goals_scored"]:
            stats.append(f"{best['goals_scored']} goal{'s' if best['goals_scored'] > 1 else ''}")
        if best["assists"]:
            stats.append(f"{best['assists']} assist{'s' if best['assists'] > 1 else ''}")
        if best["shots_on_target"]:
            stats.append(f"{best['shots_on_target']} shots on target")
        if best["key_passes"]:
            stats.append(f"{best['key_passes']} key passes")
        if best["big_chances_created"]:
            stats.append(f"{best['big_chances_created']} big chance{'s' if best['big_chances_created'] > 1 else ''} created")
        return f"{best['player_name']} — {', '.join(stats)}"

    def goalkeeper(side):
        gks = [p for p in side if p["saves"] is not None]
        if not gks:
            return "—"
        gk = gks[0]
        return f"{gk['player_name']} — {gk['saves']} saves"

    return (
        f"GOAL EVENTS:\n"
        f"  {home_name}: {goal_events(home)}\n"
        f"  {away_name}: {goal_events(away)}\n"
        f"\n"
        f"CARDS:\n"
        f"  {home_name}: {card_events(home)}\n"
        f"  {away_name}: {card_events(away)}\n"
        f"\n"
        f"STANDOUT PERFORMANCES:\n"
        f"  {home_name}: {top_performer(home)}\n"
        f"  {away_name}: {top_performer(away)}\n"
        f"\n"
        f"GOALKEEPERS:\n"
        f"  {home_name}: {goalkeeper(home)}\n"
        f"  {away_name}: {goalkeeper(away)}"
    )


def build_match_context(row: dict, player_context: str) -> str:
    return (
        f"MATCH: {row['match_name']}\n"
        f"Score: {row['score']}  (HT: {row['home_ht_goals']}-{row['away_ht_goals']})\n"
        f"Date: {row['match_date']} ({row['day_name']}, {row['kick_off_time']} — {row['period_of_day']})\n"
        f"Phase: {row['phase']}  |  Venue: {row['stadium']}  |  Referee: {row['referee']}\n"
        f"\n"
        f"HOME — {row['home_team']} [{row['home_formation']}] (Coach: {row['home_coach']})\n"
        f"  Goals: {row['home_goals']}  |  Shots: {row['home_shots']} (on target: {row['home_sog']})  |  Big chances: {row['home_big_chances']}  |  Woodwork hits: {row['home_woodwork'] or 0}\n"
        f"  Possession: {row['home_possession']}%  |  Corners: {row['home_corners']}  |  YC: {row['home_yc']}  |  RC: {row['home_rc']}\n"
        f"\n"
        f"AWAY — {row['away_team']} [{row['away_formation']}] (Coach: {row['away_coach']})\n"
        f"  Goals: {row['away_goals']}  |  Shots: {row['away_shots']} (on target: {row['away_sog']})  |  Big chances: {row['away_big_chances']}  |  Woodwork hits: {row['away_woodwork'] or 0}\n"
        f"  Possession: {row['away_possession']}%  |  Corners: {row['away_corners']}  |  YC: {row['away_yc']}  |  RC: {row['away_rc']}\n"
        f"\n"
        f"{player_context}"
    )


def build_prompt(match_context: str, personas: list[dict]) -> str:
    persona_block = "\n".join(
        f"- {p['name']}: {p['bio']}" for p in personas
    )
    persona_order = ", ".join(p["name"] for p in personas)
    return (
        "You are moderating a fan forum thread where four people discuss a Danish Superliga match.\n"
        "Rules:\n"
        "- Use ONLY the stats provided. Do not invent numbers, events, or facts not in the data.\n"
        "- Player names are provided — use them when making specific points.\n"
        "- No xG — it is not available. Do not mention it.\n"
        "- Each post must be 2-4 sentences, opinionated, and specific to this match.\n"
        "- They should reference each other to feel like a real conversation thread.\n"
        "- No generic football commentary — every sentence must be grounded in the match data.\n"
        "- Each persona's bio is law. If a persona's bio restricts them to a specific topic (e.g. only woodwork hits) or forbids them from mentioning stats, follow that strictly — even if it means ignoring other match events.\n"
        f"- When referring to other fans by name, use ONLY these exact names: {persona_order}. Never invent or use any other name.\n"
        "\n"
        f"PERSONAS:\n{persona_block}\n"
        "\n"
        f"MATCH DATA:\n{match_context}\n"
        "\n"
        f"Write exactly {len(personas)} posts in order: {persona_order}.\n"
        "Return ONLY a JSON array, no other text:\n"
        "[\n"
        + ",\n".join(f'  {{"persona": "{p["name"]}", "message": "..."}}' for p in personas)
        + "\n]"
    )


def call_groq(client: Groq, match_context: str, personas: list[dict]) -> str:
    prompt = build_prompt(match_context, personas)
    response = client.chat.completions.create(
        model=GROQ_MODEL,
        messages=[{"role": "user", "content": prompt}],
        temperature=0.8,
    )
    return response.choices[0].message.content.strip()


def parse_discussion(raw: str) -> list[dict]:
    if not isinstance(raw, str):
        raise ValueError("Discussion response is missing")
    cleaned = raw.strip()
    if cleaned.startswith("```") and cleaned.endswith("```"):
        cleaned = cleaned[3:-3].removeprefix("json").strip()
    posts = json.loads(cleaned)
    if not isinstance(posts, list) or not posts:
        raise ValueError("Expected a non-empty JSON array of persona posts")
    names = set()
    for post in posts:
        if (
            not isinstance(post, dict)
            or not isinstance(post.get("persona"), str)
            or not post["persona"].strip()
            or post["persona"] in names
            or not isinstance(post.get("message"), str)
            or not post["message"].strip()
        ):
            raise ValueError("Expected one non-empty message per persona")
        names.add(post["persona"])
    return posts


def process_round(
    con, client, personas: list[dict], db: str,
    season: str, round_number: int, force: bool, now,
) -> None:
    rows = con.execute(
        MATCH_QUERY.format(db=db, league_filter=LEAGUE_FILTER.format(db=db)),
        [season, round_number],
    ).fetchall()
    cols = [d[0] for d in con.description]

    if not rows:
        log.warning(f"No completed matches found for season={season} round={round_number}")
        return

    already_done = set()
    if not force:
        responses = con.execute(
            f"""
            SELECT match_id, raw_response FROM {db}.enrichment.match_discussion_responses
            WHERE season = ? AND round_number = ?
            QUALIFY row_number() OVER (PARTITION BY match_id ORDER BY generated_at DESC) = 1
            """,
            [season, round_number],
        ).fetchall()
        for match_id, raw in responses:
            try:
                parse_discussion(raw)
            except ValueError:
                continue
            already_done.add(match_id)

    matches = [dict(zip(cols, row)) for row in rows]
    pending = [match for match in matches if match["match_id"] not in already_done]
    skipped = len(rows) - len(pending)
    log.info(f"  Round {round_number}: {len(pending)} to generate, {skipped} skipped")

    to_insert = []
    expected_personas = {persona["name"] for persona in personas}
    player_cols = None

    for row in pending:
        log.info(f"    → {row['match_name']}")

        player_rows_raw = con.execute(PLAYER_QUERY.format(db=db), [row["match_id"]]).fetchall()
        if player_cols is None:
            player_cols = [d[0] for d in con.description]
        players = [dict(zip(player_cols, r)) for r in player_rows_raw]
        context = build_match_context(row, build_player_context(players))

        try:
            posts = parse_discussion(call_groq(client, context, personas))
            if {post["persona"] for post in posts} != expected_personas:
                raise ValueError("Discussion response does not cover every configured persona")
            to_insert.append((row["match_id"], season, round_number, row["match_name"], json.dumps(posts), now))
        except Exception as exc:
            log.error(f"    Failed for {row['match_name']}: {exc}")

        time.sleep(2)  # stay within free-tier rate limits

    if to_insert:
        with transaction(con):
            con.executemany(
                f"""
                DELETE FROM {db}.enrichment.match_discussion_responses
                WHERE match_id = ? AND season = ? AND round_number = ?
                """,
                [row[:3] for row in to_insert],
            )
            con.executemany(
                f"""
                INSERT INTO {db}.enrichment.match_discussion_responses
                    (match_id, season, round_number, match_name, raw_response, generated_at)
                VALUES (?, ?, ?, ?, ?, ?)
                """,
                to_insert,
            )
        log.info(f"  Wrote {len(to_insert)} response rows")


def ensure_output(con, db):
    create_with_history(
        con, "enrichment.match_discussion_responses", CREATE_SQL.format(db=db),
        "bronze.groq__llm_match_discussions",
    )


def ingest():
    with ingestion_connection() as (warehouse, live, _):
        con = warehouse.client
        db = current_database(con)
        ensure_output(con, db)
        if live and warehouse.type == "motherduck" and os.getenv("GROQ_API_KEY"):
            season = con.execute(
                "SELECT season FROM gold.dim_date WHERE is_current_season ORDER BY date DESC LIMIT 1"
            ).fetchone()
            if season:
                generate_discussions(con, db, season[0])


def main() -> None:
    parser = argparse.ArgumentParser(description="Generate AI round discussions via Groq")
    parser.add_argument("--season",     required=True,       help="Season, e.g. 2024/25")
    parser.add_argument("--round",      type=int,            help="Round number (default: latest completed)")
    parser.add_argument("--db",         default=DB_DEFAULT,  help="MotherDuck database name")
    parser.add_argument("--force",      action="store_true", help="Overwrite existing discussions")
    parser.add_argument("--all-rounds", action="store_true", help="Generate for all completed rounds in the season")
    args = parser.parse_args()

    token = os.environ["MOTHERDUCK_TOKEN"]
    with duckdb.connect(f"md:{args.db}", config={"motherduck_token": token}) as con:
        ensure_output(con, args.db)
        generate_discussions(con, args.db, args.season, args.round, args.all_rounds, args.force)


def generate_discussions(con, db, season, round_number=None, all_rounds=False, force=False):
    personas = load_personas(con, db)
    if not personas:
        log.error("No personas found in gold.dim_persona — build the Bruin gold assets first")
        return
    log.info(f"Loaded {len(personas)} personas: {[p['name'] for p in personas]}")

    client = Groq(api_key=os.environ["GROQ_API_KEY"])
    now = datetime.now(timezone.utc).replace(tzinfo=None)

    if all_rounds:
        rounds = [
            r[0] for r in con.execute(
                ALL_ROUNDS_SQL.format(db=db, league_filter=LEAGUE_FILTER.format(db=db)),
                [season],
            ).fetchall()
        ]
        if not rounds:
            log.error(f"No completed rounds found for season {season}")
            return
        log.info(f"Processing {len(rounds)} rounds for season {season}")
        for round_number in rounds:
            process_round(con, client, personas, db, season, round_number, force, now)

    else:
        if round_number is None:
            result = con.execute(
                LATEST_ROUND_SQL.format(db=db, league_filter=LEAGUE_FILTER.format(db=db)),
                [season],
            ).fetchone()
            round_number = result[0] if result else None
            if round_number is None:
                log.error(f"No completed rounds found for season {season}")
                return
            log.info(f"Auto-detected latest round: {round_number}")

        process_round(con, client, personas, db, season, round_number, force, now)


if __name__ == "__main__":
    if "BRUIN_VARS" in os.environ:
        ingest()
    else:
        main()
