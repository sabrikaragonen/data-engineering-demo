""" @bruin
name: bronze.sportmonks__stage_topscorers
image: python:3.12
secrets:
  - key: warehouse
depends:
  - bronze.sportmonks__seasons
  - bronze.sportmonks__stages
@bruin """

from pipeline.helpers.sportmonks.asset import ingest

ingest("sportmonks__stage_topscorers")
