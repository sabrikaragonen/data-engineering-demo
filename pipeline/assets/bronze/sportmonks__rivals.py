""" @bruin
name: bronze.sportmonks__rivals
image: python:3.12
secrets:
  - key: warehouse
depends:
  - bronze.sportmonks__teams
@bruin """

from pipeline.helpers.sportmonks.asset import ingest

ingest("sportmonks__rivals")
