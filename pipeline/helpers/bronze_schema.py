def ensure_bronze_tables(conn, tables):
    conn.execute("CREATE SCHEMA IF NOT EXISTS bronze")
    for table in tables:
        conn.execute(f"""
            CREATE TABLE IF NOT EXISTS bronze.{table} (
                id            BIGINT,
                raw_json      JSON      NOT NULL,
                _season_id    INTEGER,
                _fixture_date DATE,
                _league_id    INTEGER,
                _ingested_at  TIMESTAMP DEFAULT current_timestamp
            )
        """)
