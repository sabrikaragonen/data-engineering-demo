""" @bruin
name: bronze.sportmonks__round_statistics
image: python:3.12
secrets:
  - key: warehouse
depends:
  - bronze.sportmonks__rounds
  - bronze.sportmonks__seasons
@bruin """

from pipeline.helpers.sportmonks.asset import ingest

ingest("sportmonks__round_statistics")
