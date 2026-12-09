""" @bruin
name: bronze.highlightly__matches
image: python:3.12
secrets:
  - key: warehouse
depends:
  - bronze.highlightly__standings
@bruin """

from pipeline.helpers.highlightly.asset import ingest

ingest("highlightly__matches")
