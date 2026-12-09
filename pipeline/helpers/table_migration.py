def create_with_history(con, target, ddl, legacy, missing_columns=None):
    """Initialize a moved table once, in the same transaction as the historical copy."""
    schema, table = target.split(".")
    old_schema, old_table = legacy.split(".")
    tables = set(con.execute(
        "SELECT table_schema, table_name FROM information_schema.tables "
        "WHERE table_catalog = current_database() AND table_schema IN (?, ?)",
        [schema, old_schema],
    ).fetchall())
    if (schema, table) in tables:
        return

    con.execute("BEGIN TRANSACTION")
    try:
        con.execute(f"CREATE SCHEMA IF NOT EXISTS {schema}")
        con.execute(ddl)
        if (old_schema, old_table) in tables:
            columns = {row[0] for row in con.execute(f"DESCRIBE {legacy}").fetchall()}
            extras = [
                f", {value} AS {name}"
                for name, value in (missing_columns or {}).items()
                if name not in columns
            ]
            con.execute(f"INSERT INTO {target} BY NAME SELECT *{''.join(extras)} FROM {legacy}")
        con.execute("COMMIT")
    except BaseException:
        con.execute("ROLLBACK")
        raise
