# Football analytics with Bruin

One Bruin pipeline loads Sportmonks and Highlightly data, models it in DuckDB or MotherDuck, and runs data-quality checks. The pipeline is in `pipeline/`. Its `assets/` directory groups the warehouse and dashboard share by database. The warehouse files follow their database schemas. The Evidence projects and DaC dashboards in `dashboards/` consume the gold tables.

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

This smoke run creates `football.duckdb` with the bronze schemas, reference data and models. It needs no API keys. The asset checks include production freshness and volume thresholds, so the smoke run executes the main tasks only. The initial run bypasses SQL preflight because the tables it needs to explain are created during the run.

## DaC dashboards

The DaC YAML files in [`dashboards/`](dashboards/) sit alongside the Evidence project directories. Each dashboard uses a Bruin model in [`semantic/`](semantic/) backed by the corresponding gold fact.

- [Matches and league points](dashboards/football-matches.yml) → `team_matches`
- [Player performance](dashboards/football-players.yml) → `player_appearances`
- [Match events](dashboards/football-events.yml) → `match_events`
- [Match predictions](dashboards/football-predictions.yml) → `match_predictions`
- [Transfers](dashboards/football-transfers.yml) → `team_transfers`

After the local pipeline run, install the [DaC CLI](https://getbruin.com/docs/dac/getting-started/quickstart.html) and run from the repository root.

```sh
bruin semantic validate semantic --connection warehouse
dac --config .bruin-dac.yml check --dir .
dac --config .bruin-dac.yml serve --dir .
```

`.bruin-dac.yml` opens the local warehouse read-only so widgets can query it in parallel. A local smoke run creates the tables. Load feed data to populate the charts. For MotherDuck, pass a Bruin config whose default environment contains a `warehouse` connection with read access to the gold tables.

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
  --partition daily --max-parallel 1 pipeline/assets/warehouse/bronze/highlightly__match_details.py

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

The silver fixture detail tables compare each fixture's bronze ingestion timestamp
with the rows already loaded. A normal run replaces the rows for affected fixtures,
including fixtures whose events, stats or lineups were removed. Other silver
models and the gold facts rebuild from the retained warehouse history.

After changing a mapping seed, rebuild the dependent silver detail model to apply
the mapping to historical fixtures. For example, after updating event mappings:

```sh
bruin run --no-validation --full-refresh pipeline/assets/warehouse/silver/fixture_events.sql
```

Gold dimensions that allocate surrogate keys merge into their existing tables so IDs remain stable, including on `--full-refresh`. On MotherDuck, the Poisson prediction and optional Groq assets run after the gold models they read. They write private output tables in `enrichment/`, and the final gold facts use those outputs. Set `GROQ_API_KEY` to enable match discussions.

## Run in GitHub Actions

The **Football pipeline** workflow runs Bruin at 23:00 UTC and supports manual runs with explicit start and end dates. Set the repository variable `FOOTBALL_DATABASE` and the secrets `MOTHERDUCK_TOKEN`, `SPORTMONKS_API_KEY`, and `HIGHLIGHTLY_API_KEY`. Add `GROQ_API_KEY` if you want match discussions. Scheduled runs on a GitHub fork require enabling that workflow. **Bruin CI** runs the offline smoke test without secrets.

If you schedule the pipeline through Bruin Cloud, use that as the scheduler for the warehouse and disable the GitHub nightly workflow.

## Dashboard share

`pipeline/assets/warehouse/` builds the warehouse. `pipeline/assets/share/gold/`
copies the selected gold relations into a separate database as physical tables.
Each copy depends on its source asset. Freshness, table integrity and reconciliation
checks are declared on the asset they validate. Add a SQL asset to publish a
new gold table. Manage retired tables in the share database.

Set the GitHub Actions variable `FOOTBALL_SHARE_DATABASE` to enable publishing.
The warehouse token needs write access to that database and permission to create
it when it is missing. Keep the Evidence apps pointed at the MotherDuck share.

The scheduled workflow runs the warehouse and its checks before publishing.
To use the same sequence outside GitHub Actions:

```sh
bruin run --environment motherduck --no-validation --workers 1 --apply-interval-modifiers \
  --exclude-tag publish pipeline
bruin run --environment motherduck --no-validation --workers 1 --tag publish \
  --var '{"publish_share":true,"share_database":"superligaen_public"}' pipeline
```

For local verification, use `share_storage=duckdb` to create a separate
`<share_database>.duckdb` file. Compare warehouse tables across environments with
`bruin data-diff`.
