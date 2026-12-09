""" @bruin
name: bronze.highlightly__standings
image: python:3.12
secrets:
  - key: warehouse
@bruin """

from pipeline.helpers.highlightly.asset import ingest

ingest("highlightly__standings")
