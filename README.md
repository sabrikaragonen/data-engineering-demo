# Football analytics with Bruin

One Bruin pipeline loads Sportmonks and Highlightly data, models it in DuckDB or MotherDuck, and runs data-quality checks. The pipeline is in `pipeline/`. Its `assets/` directory follows the warehouse schemas, and `helpers/` holds provider and maintenance code. The Evidence projects in `dashboards/` consume the gold tables.

Each bronze table has its own runnable asset. Sportmonks fixtures and Highlightly
match details keep their nested payloads as JSON. Sportmonks seasons are extracted
with SQL from the league payload, which already includes the season list.
Sportmonks reference assets return rows to Bruin for full-table replacement.
Season and date-window assets replace the requested slice, including when the
provider returns an empty result for that slice.

## Run locally

Install [Bruin CLI](https://getbruin.com/docs/bruin/) and run from the repository root.

```sh
cp .bruin.yml.example .bruin.yml
bruin run --no-validation --workers 1 --only main --var ingest=false pipeline
bruin validate pipeline
```

This smoke run creates `football.duckdb` with the bronze schemas, reference data and models. It needs no API keys. The production quality checks require a populated warehouse, so the smoke run executes the main assets only. The initial run bypasses SQL preflight because the tables it needs to explain are created during the run.

## Load football data

Copy `.env.example` to `.env` and add the Sportmonks and Highlightly keys. For MotherDuck, set the database and token in the `motherduck` environment of `.bruin.yml`. Run an initial historical load against an empty warehouse.

```sh
bruin run --environment motherduck --no-validation --workers 1 --full-refresh pipeline
```

Use `--environment local` to ingest into the local DuckDB file. For subsequent runs, omit `--full-refresh`. Sportmonks and Highlightly refresh recent data in incremental mode. Highlightly's quota can require multiple passes for a historical load. For a scoped backfill, run `python -m pipeline.helpers.sportmonks.run` or `python -m pipeline.helpers.highlightly.run` with the relevant scope, then run Bruin with `--var ingest=false` to use the loaded data.

Silver and gold facts rebuild from the retained bronze history. Gold dimensions that allocate surrogate keys merge into their existing tables so IDs remain stable, including on `--full-refresh`. On MotherDuck, the Poisson prediction and optional Groq assets run after the gold models they read. They write private output tables in `enrichment/`, and the final gold facts use those outputs. Set `GROQ_API_KEY` to enable match discussions.

## Run in GitHub Actions

The **Football pipeline** workflow runs Bruin at 23:00 UTC and supports manual runs with an optional historical load. Set the repository variable `FOOTBALL_DATABASE` and the secrets `MOTHERDUCK_TOKEN`, `SPORTMONKS_API_KEY`, and `HIGHLIGHTLY_API_KEY`. Add `GROQ_API_KEY` if you want match discussions. Scheduled runs on a GitHub fork require enabling that workflow. **Bruin CI** runs the offline smoke test without secrets.

If you schedule the pipeline through Bruin Cloud, use that as the scheduler for the warehouse and disable the GitHub nightly workflow.

## Quality and warehouse tools

Bruin runs the checks in `pipeline/assets/meta/quality_checks.sql`. Use `pipeline/helpers/gold_verify.py` to snapshot and compare local gold tables around a model change. The manual MotherDuck copy tools live in `pipeline/helpers/warehouse/`.

## Dashboards

The Evidence apps retain their gold table contracts. Set `FOOTBALL_SHARE_DATABASE` to refresh your MotherDuck share after the GitHub Actions run passes. To publish manually, run `python pipeline/helpers/publish/refresh_share.py --source YOUR_DB --target YOUR_SHARE_DB` with the MotherDuck token. Configure your Evidence connection and Vercel deployment for that share.
