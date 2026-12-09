""" @bruin
name: bronze.sportmonks__rivals
image: python:3.12
secrets:
  - key: warehouse
depends:
  - bronze.sportmonks__teams
@bruin """

ENDPOINTS = (
    {
        "table":    "sportmonks__rivals",
        "path":     "/rivals/teams/{team_id}",
        "strategy": "team_based",
        "delete":   "global",
        "includes": "team;rival",
        "modes":    ["full", "incremental"],
    },
)


if __name__ == "__main__":
    from pipeline.helpers.sportmonks.asset import ingest

    ingest(ENDPOINTS)
