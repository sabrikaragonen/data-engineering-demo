""" @bruin
name: bronze.highlightly__match_details
image: python:3.12
secrets:
  - key: warehouse
depends:
  - bronze.highlightly__matches
@bruin """

from pipeline.helpers.highlightly.asset import ingest

ingest("highlightly__match_details")
