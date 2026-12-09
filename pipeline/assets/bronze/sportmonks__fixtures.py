""" @bruin
name: bronze.sportmonks__fixtures
image: python:3.12
secrets:
  - key: warehouse
depends:
  - bronze.sportmonks__seasons
@bruin """

ENDPOINTS = (
    {
        "table":    "sportmonks__fixtures",
        "path":     "/fixtures/between/{from_date}/{to_date}",
        "strategy": "date_based",
        "delete":   "date_window",
        "includes": (
            # Scores + sub-entities
            "scores;scores.type;scores.participant;scores.fixture;"
            # Core match context
            "participants;venue;round;stage;group;aggregate;state;"
            "sport;league;season;"
            # Events + all sub-entities
            "events;events.type;events.player;events.relatedPlayer;"
            "events.participant;events.subType;events.period;events.fixture;"
            # Timeline, statistics, metadata, commentary, broadcasting
            "timeline;statistics;metadata;comments;tvStations;"
            # Referees  (coaches is undocumented but confirmed via API probe)
            "referees.referee;coaches;"
            # Periods + all sub-entities
            "periods;periods.type;periods.statistics;periods.events;"
            "periods.timeline;periods.fixture;"
            # Lineups + all sub-entities (details = per-player match stats)
            "lineups;lineups.player;lineups.position;lineups.type;"
            "lineups.detailedPosition;lineups.details;lineups.fixture;"
            # Formations + sub-entities
            "formations;formations.participant;formations.fixture;"
            # Absent players and weather
            "sidelined;weatherReport"
            # Blocked on free plan — do not add:
            # trends, odds, premiumOdds, inplayOdds, prematchNews,
            # postmatchNews, predictions, ballCoordinates
        ),
        "modes":    ["full", "incremental"],
    },
)


if __name__ == "__main__":
    from pipeline.helpers.sportmonks.asset import ingest

    ingest(ENDPOINTS)
