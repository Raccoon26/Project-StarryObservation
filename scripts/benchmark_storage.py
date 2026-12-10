#!/usr/bin/env python3
"""Build and query synthetic SQLite fixtures in a temporary directory outside the checkout."""
import argparse
from collections import defaultdict
from datetime import datetime, timezone
import hashlib
import json
from pathlib import Path
import platform
import random
import resource
import sqlite3
import statistics
import tempfile
from time import perf_counter

ROOT = Path(__file__).resolve().parents[1]
SCHEMA = ROOT / "Core" / "Storage" / "SQL"
LOCALES = json.loads((ROOT / "localization" / "LOCALE_MANIFEST.json").read_text())["locales"]
LOCALE_IDS = [entry["id"] for entry in LOCALES]
EXTRA = "af am be ca cy et eu ga gl gu is ka kk km lt lv mk".split()
SIZES = {"small": (120, 13), "sparse33": (120_000, 13_000), "dense50": (120_000, 13_000)}
SELECT = "SELECT o.id,o.kind,a.ra_degrees,a.dec_degrees,a.frame,a.epoch,a.visual_magnitude,o.source_id"


def timing(body):
    start = perf_counter()
    result = body()
    return result, round(1000 * (perf_counter() - start), 3)


def create_catalog(path, scenario):
    stars, deep = SIZES[scenario]
    locales = LOCALE_IDS + (EXTRA if scenario == "dense50" else [])
    count = stars + deep
    db = sqlite3.connect(path)
    db.execute("PRAGMA foreign_keys=ON")
    db.execute("PRAGMA synchronous=FULL")
    db.executescript((SCHEMA / "catalog-v1.sql").read_text())

    def physical():
        with db:
            db.execute("INSERT INTO source VALUES ('fixture','Synthetic','generator','1','test only','Fixture')")
            db.executemany("INSERT INTO locale VALUES (?)", ((locale,) for locale in locales))
            for start in range(0, count, 2048):
                indices = range(start, min(start + 2048, count))
                db.executemany("INSERT INTO object VALUES (?,?,'fixture')",
                               ((oid(i), "star" if i < stars else "deepSky") for i in indices))
                db.executemany("""INSERT INTO astrometry(object_id,frame,epoch,ra_degrees,dec_degrees,visual_magnitude)
                                  VALUES (?,'ICRS','J2000',?,?,?)""",
                               ((oid(i), (i * 593 % 36000) / 100, (i * 273 % 18001) / 100 - 90, i % 140 / 10)
                                for i in indices))
                db.executemany("INSERT INTO identifier_claim VALUES ('SYN',?,?,?,'fixture','verified','synthetic')",
                               ((str(i), str(i), oid(i)) for i in indices))
                db.executemany("INSERT INTO identifier_resolution VALUES ('SYN',?,'resolved',?,'fixture','synthetic')",
                               ((str(i), oid(i)) for i in indices))

    _, physical_ms = timing(physical)

    def localized():
        with db:
            for (index, locale) in enumerate(locales):
                # Dense names cover every deep-sky object in every test locale. Descriptions remain selective.
                if scenario == "dense50":
                    members = list(range(stars, count)) + list(range(index, min(stars, 2000), 19))
                else:
                    members = list(range(count)) if index == 0 else list(range(index, count, 521 + index))
                db.executemany("""INSERT INTO alias VALUES (?,?,?,?,'fixture','REVIEWED')""",
                               ((locale, f"fixture {i:06}", oid(i), f"fixture {i:06}") for i in members))
                detailed = members[::1000] if scenario == "dense50" else members[:10]
                db.executemany("""INSERT INTO localized_text VALUES
                                  (?,?,?,NULL,?,?,'REVIEWED','REVIEWED','1','fixture','synthetic')""",
                               ((oid(i), locale, f"fixture {i:06}", "Synthetic text. " * 5,
                                 "Synthetic detail. " * 20) for i in detailed))

    _, localized_ms = timing(localized)
    db.execute("ANALYZE")
    db.commit()
    assert db.execute("PRAGMA quick_check").fetchone() == ("ok",)
    assert db.execute("PRAGMA foreign_key_check").fetchone() is None
    rows = {table: db.execute(f"SELECT count(*) FROM {table}").fetchone()[0]
            for table in ("object", "alias", "localized_text")}
    try:
        indexes = db.execute("""
            SELECT COALESCE(SUM(d.pgsize),0) FROM dbstat d JOIN sqlite_schema s ON s.name=d.name
            WHERE s.type='index' OR s.name='alias'
        """).fetchone()[0]
    except sqlite3.OperationalError:
        indexes = None
    db.close()
    return {"stars": stars, "deep_sky": deep, "locales": len(locales), "rows": rows,
            "db_bytes": path.stat().st_size, "index_and_alias_btree_bytes": indexes,
            "physical_transaction_ms": physical_ms, "localized_transaction_ms": localized_ms}


def oid(index):
    return f"synthetic:{index:06}"


def query_catalog(path, count):
    def open_catalog():
        db = sqlite3.connect(path.as_uri() + "?mode=ro", uri=True)
        assert db.execute("PRAGMA user_version").fetchone() == (1,)
        return db

    db, connection_ms = timing(open_catalog)
    rng = random.Random(730)
    times = defaultdict(list)
    plans = {}
    for _ in range(700):
        i = rng.randrange(count)
        ra = rng.uniform(0, 340)
        arguments = {
            "id": (SELECT + " FROM object o LEFT JOIN astrometry a ON a.object_id=o.id WHERE o.id=?", (oid(i),)),
            "number": ("""SELECT r.status,r.object_id,c.review FROM identifier_resolution r LEFT JOIN identifier_claim c
                          USING(namespace,normalized,object_id,source_id) WHERE r.namespace=? AND r.normalized=?""",
                       ("SYN", str(i))),
            "kind_page": (SELECT + """ FROM object o LEFT JOIN astrometry a ON a.object_id=o.id
                                      WHERE o.kind=? AND o.id>? ORDER BY o.id LIMIT ?""", ("star", oid(i // 2), 50)),
            "coordinate_page": (SELECT + """ FROM astrometry a JOIN object o ON o.id=a.object_id
                                            WHERE a.ra_degrees BETWEEN ? AND ? AND a.dec_degrees BETWEEN ? AND ?
                                            AND (a.ra_degrees,a.object_id) > (?,?) ORDER BY a.ra_degrees,a.object_id LIMIT ?""",
                                (ra, ra + 15, -22, 22, ra, "", 50)),
            "magnitude_page": (SELECT + """ FROM astrometry a JOIN object o ON o.id=a.object_id WHERE a.visual_magnitude
                                            BETWEEN ? AND ? AND (a.visual_magnitude,a.object_id) > (?,?)
                                            ORDER BY a.visual_magnitude,a.object_id LIMIT ?""", (5, 7, 5, "", 50)),
            "alias_prefix": ("""SELECT object_id,spelling,search_key FROM alias WHERE locale_id=? AND search_key>=?
                                AND search_key<? AND (search_key,object_id,spelling) > (?,?,?) AND review='REVIEWED'
                                ORDER BY search_key,object_id,spelling LIMIT ?""",
                             (LOCALE_IDS[0 if _ % 2 == 0 else (_ % len(LOCALE_IDS))], f"fixture {i:06}"[:-2],
                              f"fixture {i:06}"[:-2] + ":", f"fixture {i:06}"[:-2], "", "", 50)),
        }
        for key, (sql, args) in arguments.items():
            if key not in plans:
                plans[key] = [row[-1] for row in db.execute("EXPLAIN QUERY PLAN " + sql, args)]
            start = perf_counter()
            db.execute(sql, args).fetchall()
            times[key].append(1000 * (perf_counter() - start))
    db.close()
    return {"initial_read_only_connect_ms": connection_ms, "plans": plans,
            "query_ms": {name: {"p50": round(statistics.median(s), 4),
                                "p95": round(statistics.quantiles(s, n=20)[18], 4)} for name, s in times.items()}}


def migration(path):
    db = sqlite3.connect(path)
    db.executescript((SCHEMA / "user-v1.sql").read_text())
    with db:
        db.executemany("INSERT INTO observation VALUES (?,NULL,NULL,0,'UTC','Synthetic',NULL,NULL)",
                       ((str(i),) for i in range(10_000)))
    backup = sqlite3.connect(path.with_suffix(".backup"))
    _, snapshot_ms = timing(lambda: db.backup(backup))
    assert backup.execute("PRAGMA integrity_check").fetchone() == ("ok",)
    backup.close()

    def migrate():
        sql = "\n".join((SCHEMA / filename).read_text() for filename in ("user-v2.sql", "user-v3.sql"))
        db.executescript("BEGIN IMMEDIATE;\n" + sql)
        assert db.execute("PRAGMA quick_check").fetchone() == ("ok",)
        assert db.execute("PRAGMA foreign_key_check").fetchone() is None
        db.commit()

    _, version_ms = timing(migrate)
    assert db.execute("SELECT count(*) FROM observation").fetchone() == (10_000,)
    assert db.execute("PRAGMA user_version").fetchone() == (3,)
    db.close()
    return {"observation_rows": 10_000, "snapshot_ms": snapshot_ms, "v1_to_v3_transaction_ms": version_ms}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("scenario", choices=SIZES)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory(prefix="starry-storage-bench-") as temp:
        root = Path(temp)
        if root.resolve().is_relative_to(ROOT):
            raise SystemExit("Benchmark scratch directory must stay outside the checkout.")
        path = root / "catalog.sqlite"
        report = create_catalog(path, args.scenario)
        report.update(query_catalog(path, report["rows"]["object"]))
        report["migration"] = migration(root / "user.sqlite")
        digest = hashlib.sha256()
        with path.open("rb") as contents:
            for chunk in iter(lambda: contents.read(1024 * 1024), b""):
                digest.update(chunk)
        checksum = digest.hexdigest()
        report["synthetic_manifest"] = {
            "schemaVersion": 1, "dataVersion": args.scenario + "-v1", "createdUTC": datetime.now(timezone.utc).isoformat(timespec="seconds").replace("+00:00","Z"),
            "sources": [{"name": "Synthetic test generator", "origin": "scripts/benchmark_storage.py",
                         "version": "1", "license": "test only", "attribution": "Starry Observation fixture"}],
            "generatorVersion": "1", "fileSHA256": checksum, "review": "synthetic",
            "objectCounts": {"star": report["stars"], "deepSky": report["deep_sky"]},
            "scope": "Performance tests", "restrictions": ["Never distribute as observational data"],
        }
        report["environment"] = {"host": platform.platform(), "sqlite": sqlite3.sqlite_version,
                                 "python": platform.python_version(),
                                 "peak_rss_bytes": resource.getrusage(resource.RUSAGE_SELF).ru_maxrss *
                                                   (1 if platform.system() == "Darwin" else 1024)}
        print(json.dumps(report, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
