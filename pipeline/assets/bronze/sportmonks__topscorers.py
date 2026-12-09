""" @bruin
name: bronze.sportmonks__topscorers
image: python:3.12
secrets:
  - key: warehouse
depends:
  - bronze.sportmonks__seasons
@bruin """

from pipeline.helpers.sportmonks.asset import ingest

ingest("sportmonks__topscorers")
