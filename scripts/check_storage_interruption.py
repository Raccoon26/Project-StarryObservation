#!/usr/bin/env python3
"""Exercise SQLite hot-journal recovery after abrupt loss of a migration process."""
from pathlib import Path
import os
import sqlite3
import subprocess
import sys
import tempfile

SQL = Path(__file__).resolve().parents[1] / "Core" / "Storage" / "SQL"


def interrupt(path):
    db = sqlite3.connect(path)
    db.execute("PRAGMA foreign_keys=ON")
    db.execute("PRAGMA journal_mode=DELETE")
    db.execute("PRAGMA synchronous=FULL")
    db.execute("PRAGMA cache_size=5")
    db.executescript("BEGIN IMMEDIATE;\n" + (SQL / "user-v2.sql").read_text())
    db.execute("UPDATE observation SET notes=?", ("uncommitted " * 1000,))
    if db.execute("PRAGMA user_version").fetchone() != (2,):
        raise SystemExit("Migration did not reach the intended interruption boundary")
    # No COMMIT, connection.close or Python cleanup.
    os._exit(86)


def verify():
    with tempfile.TemporaryDirectory(prefix="starry-rollback-") as directory:
        path = Path(directory) / "test.sqlite"
        db = sqlite3.connect(path)
        db.executescript((SQL / "user-v1.sql").read_text())
        with db:
            db.executemany("INSERT INTO observation VALUES (?,NULL,NULL,0,'UTC','original',NULL,NULL)",
                           ((str(i),) for i in range(1000)))
        db.close()
        result = subprocess.run([sys.executable, __file__, "interrupt", str(path)], check=False)
        assert result.returncode == 86, result.returncode
        assert path.with_suffix(".sqlite-journal").stat().st_size > 512
        db = sqlite3.connect(path)
        assert db.execute("PRAGMA user_version").fetchone() == (1,)
        assert db.execute("SELECT count(*) FROM observation WHERE notes='original'").fetchone() == (1000,)
        assert db.execute("SELECT count(*) FROM sqlite_schema WHERE name='capture_session'").fetchone() == (0,)
        assert db.execute("PRAGMA quick_check").fetchone() == ("ok",)
        db.close()
    print("PASS: interrupted migration recovered original SQLite schema and 1000 synthetic records")


if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[1] == "interrupt":
        interrupt(sys.argv[2])
    else:
        verify()
