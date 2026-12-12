#!/usr/bin/env python3
"""Generate disposable, deterministic DEV-08 search fixtures and measure the Swift read path."""
import argparse
import json
from pathlib import Path
import sqlite3
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = ROOT / "localization/LOCALE_MANIFEST.json"
EXTRA_LOCALES = [f"q{chr(n)}z" for n in range(ord("a"), ord("r"))]


def objects(count, star_count):
    for i in range(1, count + 1):
        yield f"synthetic:{i:06}", "star" if i <= star_count else "deepSky", "fixture"


def aliases(count, tags, dense):
    for i in range(1, count + 1):
        for j, tag in enumerate(tags):
            # All records have an English key. Additional names are sparse except in the 50-locale stress run.
            if tag == "en" or (i * 23 + j * 17) % (5 if dense else 37) == 0:
                name = f"fixture {i % 29:02} sector {i:06}"
                spelling = name if j % 3 else f"sector {i:06} {name}"
                yield tag, spelling, f"synthetic:{i:06}", spelling, "fixture", "REVIEWED"


def build(path, count, stars, tags, dense, fts):
    started = time.monotonic()
    with sqlite3.connect(path) as db:
        db.executescript((ROOT / "Core/Storage/SQL/catalog-v1.sql").read_text())
        db.execute("PRAGMA foreign_keys=ON")
        with db:
            db.execute("INSERT INTO source VALUES ('fixture','Synthetic DEV-08','generator','1','test only','fixture')")
            db.executemany("INSERT INTO locale VALUES (?)", ((tag,) for tag in tags))
            db.executemany("INSERT INTO object VALUES (?,?,?)", objects(count, stars))
            db.executemany("INSERT INTO astrometry(object_id,visual_magnitude) VALUES (?,?)",
                           ((f"synthetic:{i:06}", (i % 200) / 10 - 3) for i in range(1, count + 1)))
            db.executemany("INSERT INTO identifier_claim VALUES ('HIP',?,?,?,'fixture','verified','synthetic')",
                           ((str(i), f"HIP {i}", f"synthetic:{i:06}") for i in range(1, stars + 1)))
            db.execute("""INSERT INTO identifier_resolution
                SELECT namespace,normalized,'resolved',object_id,source_id,evidence FROM identifier_claim""")
            db.executemany("INSERT INTO alias VALUES (?,?,?,?,?,?)", aliases(count, tags, dense))
            db.execute("""INSERT INTO localized_text SELECT object_id,locale_id,spelling,NULL,NULL,NULL,
                        'REVIEWED','MISSING','1','fixture',NULL FROM alias WHERE locale_id='en'""")
            if fts:
                db.execute("""CREATE VIRTUAL TABLE alias_trigram USING fts5(
                    search_key, locale_id UNINDEXED, object_id UNINDEXED, spelling UNINDEXED, tokenize='trigram')""")
                db.execute("""INSERT INTO alias_trigram
                    SELECT search_key,locale_id,object_id,spelling FROM alias WHERE review='REVIEWED'""")
                db.execute("INSERT INTO alias_trigram(alias_trigram) VALUES ('optimize')")
        assert db.execute("PRAGMA quick_check").fetchone() == ("ok",)
        assert db.execute("PRAGMA foreign_key_check").fetchone() is None
        index, fts_bytes = db.execute("""
            SELECT sum(CASE WHEN n.type='index' OR d.name='alias' THEN d.pgsize ELSE 0 END),
                   sum(CASE WHEN d.name GLOB 'alias_trigram_*' THEN d.pgsize ELSE 0 END)
            FROM dbstat d LEFT JOIN sqlite_schema n ON d.name=n.name
            """).fetchone()
        plans = {}
        queries = {
            "id": ("SELECT object_id FROM identifier_resolution WHERE namespace=? AND normalized=?", ("HIP", "30")),
            "prefix": ("SELECT object_id FROM alias WHERE locale_id=? AND search_key>=? AND search_key<?",
                       ("en", "fixture 02", "fixture 03")),
            "filter": ("SELECT id FROM object WHERE kind=? AND id>? ORDER BY id LIMIT ?", ("star", "synthetic:033000", 24)),
        }
        if fts:
            queries["trigram"] = ("SELECT object_id FROM alias_trigram WHERE alias_trigram MATCH ?", ('"ector 000042"',))
        for mode, (sql, params) in queries.items():
            plans[mode] = [row[3] for row in db.execute("EXPLAIN QUERY PLAN " + sql, params)]
        print(json.dumps({"objects": count, "stars": stars, "locales": len(tags), "fts": fts, "dense": dense,
                          "db_bytes": path.stat().st_size, "btree_bytes": index, "fts_bytes": fts_bytes,
                          "alias_count": db.execute("SELECT count(*) FROM alias").fetchone()[0],
                          "build_seconds": round(time.monotonic() - started, 2), "plans": plans}), flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("executable", type=Path)
    parser.add_argument("--samples", type=int, default=101)
    args = parser.parse_args()
    tags = [row["id"] for row in json.loads(MANIFEST.read_text())["locales"]]
    scenarios = [(1000, 900, tags[:5], False, False), (10000, 9000, tags, False, False),
                 (120000, 120000, tags, False, False), (133000, 120000, tags, False, True),
                 (133000, 120000, tags + EXTRA_LOCALES, True, True)]
    for count, stars, locales, dense, fts in scenarios:
        with tempfile.TemporaryDirectory(prefix="starry-search-benchmark-") as temp:
            db = Path(temp) / "synthetic.sqlite"
            build(db, count, stars, locales, dense, fts)
            subprocess.run([str(args.executable.resolve()), str(db), str(args.samples), str(len(locales)), str(stars)],
                           check=True)


if __name__ == "__main__":
    main()
