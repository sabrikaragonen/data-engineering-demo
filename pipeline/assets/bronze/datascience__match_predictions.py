""" @bruin
name: bronze.datascience__match_predictions
image: python:3.12
secrets:
  - key: warehouse
depends:
  - gold.dim_date
  - gold.dim_league
  - gold.dim_match
  - gold.dim_match_result
  - gold.dim_team_side
  - gold.fct_team_matches
@bruin """

from pipeline.helpers.datascience.predict_match_outcomes import ingest

ingest()
