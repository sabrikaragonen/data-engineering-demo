""" @bruin
name: bronze.groq__llm_match_discussions
image: python:3.12
secrets:
  - key: warehouse
depends:
  - gold.dim_coach
  - gold.dim_date
  - gold.dim_formation
  - gold.dim_league
  - gold.dim_match
  - gold.dim_match_result
  - gold.dim_persona
  - gold.dim_player
  - gold.dim_referee
  - gold.dim_stadium
  - gold.dim_team
  - gold.dim_team_side
  - gold.dim_time
  - gold.fct_player_appearances
  - gold.fct_team_matches
@bruin """

from pipeline.helpers.groq.generate_round_discussions import ingest

ingest()
