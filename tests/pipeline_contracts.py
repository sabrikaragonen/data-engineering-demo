import subprocess
import tempfile
from pathlib import Path

import duckdb


def check_fixture_refresh():
    asset = "pipeline/assets/warehouse/silver/fixture_events.sql"
    incremental = subprocess.check_output(["bruin", "render", asset], text=True)
    full = subprocess.check_output(["bruin", "render", "--full-refresh", asset], text=True)
    with tempfile.TemporaryDirectory() as directory, duckdb.connect(
        str(Path(directory) / "fixture.test.duckdb")
    ) as db:
        db.execute("""
            CREATE SCHEMA bronze;
            CREATE SCHEMA silver;
            CREATE TABLE bronze.sportmonks__fixtures (
                id BIGINT, raw_json JSON, _ingested_at TIMESTAMP
            );
            CREATE TABLE bronze.highlightly__match_details AS
                SELECT * FROM bronze.sportmonks__fixtures;
            CREATE TABLE silver.event_types_highlightly (
                highlightly_type VARCHAR, type_id INTEGER, info VARCHAR,
                addition VARCHAR, type_name VARCHAR, type_developer_name VARCHAR
            );
            INSERT INTO bronze.sportmonks__fixtures VALUES
                (1, '{"events":[{"id":10}]}', '2025-01-01'),
                (2, '{"events":[{"id":20}]}', '2025-03-01'),
                (3, '{"events":[{"id":30}]}', '2025-01-01');
            INSERT INTO bronze.highlightly__match_details VALUES
                (2, '{"events":[{"type":"Goal","time":"59"}]}', '2025-01-01');
        """)
        db.execute(incremental)
        assert db.execute("SELECT count(*) FROM silver.fixture_events").fetchone() == (4,)

        # The older fixture lost every event. It must be cleared even though
        # it yields no staged rows and the newer fixture sets a later timestamp.
        db.execute("""
            UPDATE bronze.sportmonks__fixtures
            SET raw_json = '{"events":[]}', _ingested_at = '2025-02-01'
            WHERE id = 1;
            DELETE FROM bronze.sportmonks__fixtures WHERE id = 2;
        """)
        expected = [(2, "highlightly"), (3, "sportmonks")]
        query = "SELECT fixture_id, _source FROM silver.fixture_events ORDER BY ALL"
        for sql in (incremental, incremental, full):
            db.execute(sql)
            assert db.execute(query).fetchall() == expected


def check_evidence_share():
    queries = sorted(Path("dashboards").glob("*/sources/**/*.sql"))
    assert queries, "No Evidence source SQL files found"
    with duckdb.connect() as db:
        db.execute("ATTACH 'football_public.duckdb' AS superligaen (READ_ONLY)")
        assert db.execute("SELECT count(published_at_utc) FROM superligaen.gold.dashboard_refresh").fetchone() == (1,)
        for query in queries:
            try:
                db.execute(query.read_text()).fetchall()
            except duckdb.Error as error:
                raise RuntimeError(f"Evidence query failed: {query}") from error
    print(f"Executed {len(queries)} Evidence source queries against the fresh dashboard share.")


if __name__ == "__main__":
    check_fixture_refresh()
    check_evidence_share()
