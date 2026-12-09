""" @bruin
name: bronze.sportmonks__teams
image: python:3.12
secrets:
  - key: warehouse
depends:
  - bronze.sportmonks__seasons
@bruin """

ENDPOINTS = (
    {
        "table":       "sportmonks__teams",
        "path":        "/teams/seasons/{season_id}",
        "strategy":    "season_based",
        "delete":      "seasonal",
        "includes":    "sport;country;venue;coaches;rivals;activeSeasons;statistics",
        # team_map built here drives rivals below and populates ctx.all_team_ids
        "context_key": "team_map",
        "modes":       ["full", "incremental"],
    },
)


if __name__ == "__main__":
    from pipeline.helpers.sportmonks.asset import ingest

    ingest(ENDPOINTS)
