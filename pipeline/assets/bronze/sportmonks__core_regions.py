""" @bruin
name: bronze.sportmonks__core_regions
image: python:3.12
secrets:
  - key: warehouse
@bruin """

from pipeline.helpers.sportmonks.asset import ingest

ingest("sportmonks__core_regions")
