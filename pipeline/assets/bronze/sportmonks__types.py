""" @bruin
name: bronze.sportmonks__types
image: python:3.12
secrets:
  - key: warehouse
@bruin """

from pipeline.helpers.sportmonks.asset import ingest

ingest("sportmonks__types")
