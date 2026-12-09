# Football analytics with Bruin

One Bruin pipeline loads Sportmonks and Highlightly data, models it in DuckDB or MotherDuck, and runs data-quality checks. The pipeline is in `pipeline/`. Its `assets/` directory follows the warehouse schemas, and `helpers/` holds shared code. The Evidence projects in `dashboards/` consume the gold tables.

Each bronze table has its own runnable asset. Sportmonks fixtures and Highlightly
match details keep their nested payloads as JSON. Sportmonks seasons are extracted
with SQL from the league payload, which already includes the season list.
Sportmonks reference assets return rows to Bruin for full-table replacement.
Sportmonks season and date-window assets replace the requested slice. Highlightly
details fetch the finished matches in the requested window and merge by match ID.
Quota exhaustion fails the detail asset before Bruin writes any rows.

## Run locally

Install [Bruin CLI](https://getbruin.com/docs/bruin/) and run from the repository root.

```sh
cp .bruin.yml.example .bruin.yml
bruin run --no-validation --workers 1 --only main --var ingest=false pipeline
bruin validate pipeline
```

This smoke run creates `football.duckdb` with the bronze schemas, reference data and models. It needs no API keys. The production quality checks require a populated warehouse, so the smoke run executes the main assets only. The initial run bypasses SQL preflight because the tables it needs to explain are created during the run.

## Load football data

Copy `.env.example` to `.env` and add the Sportmonks and Highlightly keys. For MotherDuck, set the database and token in the `motherduck` environment of `.bruin.yml`. The scheduled run uses each asset's interval modifiers.

```sh
bruin run --environment motherduck --no-validation --workers 1 --apply-interval-modifiers pipeline
```

For a backfill, use explicit dates without interval modifiers. For example,
load the Highlightly match lists for the seasons in scope, then backfill details
one date at a time. The provider quota is shared across those API requests. Set
`HIGHLIGHTLY_DAILY_BUDGET` for a plan with a different daily limit.
Resume a stopped backfill with the ID printed by Bruin after the quota resets.

```sh
bruin run --environment motherduck --no-validation --workers 1 \
  --start-date 2025-04-01 --end-date 2025-04-07 \
  --selector +bronze.highlightly__matches pipeline

bruin backfill --environment motherduck --no-validation --workers 1 \
  --start-date 2025-04-01 --end-date 2025-04-07 \
  --partition daily --max-parallel 1 pipeline/assets/bronze/highlightly__match_details.py

bruin run --environment motherduck --workers 1 --var ingest=false pipeline
```

Sportmonks fixtures and transfers use the requested date window. Sportmonks
season tables refresh the complete seasons that overlap that window. If the
transfer date endpoint rejects older history, use a targeted
`bruin run --full-refresh --selector +bronze.sportmonks__transfers` with a
window covering the team seasons you want to load. That calls the team-history
endpoint and rebuilds the transfer table.

For a one-day `bruin run`, give `--end-date` as `YYYY-MM-DD 23:59:59`.
`bruin backfill --partition daily` sets those bounds automatically.
Use `--environment local` to write to the local DuckDB file.

Silver and gold facts rebuild from the retained bronze history. Gold dimensions that allocate surrogate keys merge into their existing tables so IDs remain stable, including on `--full-refresh`. On MotherDuck, the Poisson prediction and optional Groq assets run after the gold models they read. They write private output tables in `enrichment/`, and the final gold facts use those outputs. Set `GROQ_API_KEY` to enable match discussions.

## Run in GitHub Actions

The **Football pipeline** workflow runs Bruin at 23:00 UTC and supports manual runs with explicit start and end dates. Set the repository variable `FOOTBALL_DATABASE` and the secrets `MOTHERDUCK_TOKEN`, `SPORTMONKS_API_KEY`, and `HIGHLIGHTLY_API_KEY`. Add `GROQ_API_KEY` if you want match discussions. Scheduled runs on a GitHub fork require enabling that workflow. **Bruin CI** runs the offline smoke test without secrets.

If you schedule the pipeline through Bruin Cloud, use that as the scheduler for the warehouse and disable the GitHub nightly workflow.

## Quality and warehouse tools

Bruin runs the checks in `pipeline/assets/meta/quality_checks.sql`. Use `pipeline/tools/gold_verify.py` to snapshot and compare local gold tables around a model change. The manual MotherDuck copy tools live in `pipeline/tools/`.

## Dashboards

The Evidence apps retain their gold table contracts. Set `FOOTBALL_SHARE_DATABASE` to refresh your MotherDuck share after the GitHub Actions run passes. To publish manually, run `python pipeline/tools/refresh_share.py --source YOUR_DB --target YOUR_SHARE_DB` with the MotherDuck token. Configure your Evidence connection and Vercel deployment for that share.
