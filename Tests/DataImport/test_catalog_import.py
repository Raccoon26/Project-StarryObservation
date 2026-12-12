import csv
import gzip
import io
import json
import sqlite3
import sys
import tempfile
import unittest
from contextlib import closing
from copy import deepcopy
from pathlib import Path
from unittest.mock import Mock

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "scripts"))
import catalog_import as ci
import catalog_sources as sources
import fetch_catalog_source as fetch


def fixture():
    source = "fixture:source"
    records = [
        {"id": "fixture:star-a", "kind": "star", "sourceID": source, "sourceRecord": "row-a",
         "astrometry": {"ra_degrees": 359.875, "dec_degrees": -25, "frame": "ICRS", "epoch": "J2000.0",
                        "proper_motion_ra_mas_year": 0, "proper_motion_dec_mas_year": -1.25, "parallax_mas": -0.4,
                        "visual_magnitude": -0.12, "photometric_band": "V"},
         "provenance": {k: {"method": method} for k, method in {
             "ra_degrees":"fixture", "dec_degrees":"fixture", "proper_motion_ra_mas_year":"mu-alpha-cos-delta",
             "proper_motion_dec_mas_year":"fixture", "parallax_mas":"synthetic negative signed value",
             "visual_magnitude":"fixture"}.items()},
         "claims":[{"namespace":"HIP","number":"0042","review":"verified","evidence":"Test-only synthetic crosswalk"},
                   {"namespace":"HD","number":"120","review":"verified","evidence":"Synthetic first component"}],
         "localized": [{"locale":"ja","translationReview":"DRAFT","scientificReview":"DRAFT",
                        "commonName":"合成の星", "citation":"Synthetic fixture", "aliases":[
                            {"spelling":"合成の星","searchKey":"合成の星"}]}]},
        {"id":"fixture:star-b","kind":"star","sourceID":source,"sourceRecord":"row-b",
         "claims":[{"namespace":"HD","number":"120","review":"unresolved","evidence":"Synthetic second component"}]},
        {"id":"fixture:deep-sky", "kind":"deepSky","sourceID":source,"sourceRecord":"row-c",
         "claims":[{"namespace":"NGC","number":"0050A","review":"verified","evidence":"Synthetic distinct suffix"}]},
    ]
    return {"scope":"synthetic","version":"fixture-1","createdUTC":"2026-12-12T00:00:00Z",
            "sources":[source],"records":records,"policies":["Synthetic schema and identity coverage"],
            "identity_ledger":[dict(sourceID=source, sourceRecord=r["sourceRecord"], objectID=r["id"],
                                    evidence="Synthetic reviewed identity") for r in records]}


class CatalogFixtureTests(unittest.TestCase):
    def setUp(self):
        self.context = tempfile.TemporaryDirectory()
        self.addCleanup(self.context.cleanup)
        self.root = Path(self.context.name)
        self.registry = sources.validate_registry(sources.load_json(ci.REGISTRY))

    def create(self, name="out", spec=None):
        return ci.build(fixture() if spec is None else spec, self.root / name, self.registry, {})

    def test_reproducible_sqlite_manifest_and_unicode(self):
        a, b = self.create("a"), self.create("b")
        self.assertEqual(a, b)
        self.assertEqual(a["objectCounts"], {"star": 2, "deepSky": 1})
        self.assertEqual(a["localeCounts"], {"ja": 1})
        self.assertEqual(a["aliasCount"], 1)
        self.assertEqual(a, ci.validate_directory(self.root/"a", self.registry))
        with closing(ci.sqlite_connect(self.root/"a/catalog.sqlite")) as db:
            self.assertEqual(db.execute("SELECT status,object_id FROM identifier_resolution ORDER BY namespace").fetchall(),
                             [("ambiguous",None),("resolved","fixture:star-a"),("resolved","fixture:deep-sky")])
            pm, par, distance = db.execute(
                "SELECT proper_motion_ra_mas_year,parallax_mas,distance FROM astrometry").fetchone()
            self.assertEqual((pm, par, distance), (0.0, -0.4, None))
            self.assertEqual(db.execute("SELECT search_key FROM alias").fetchone(), ("合成の星",))
            with self.assertRaises(sqlite3.OperationalError):
                db.execute("DELETE FROM object")

    def test_same_semantic_rows_after_reordering(self):
        simple = fixture()
        reversed_spec = {**simple, "records": list(reversed(simple["records"]))}
        a, b = self.create("first", simple), self.create("reversed", reversed_spec)
        self.assertEqual(a["normalizedSHA256"], b["normalizedSHA256"])
        self.assertNotEqual(a["normalizedInputSHA256"], b["normalizedInputSHA256"])

    def test_duplicate_ids_foreign_fields_unsupported_locale_and_epoch(self):
        for case in ("duplicate", "locale", "epoch", "motion", "unmapped", "provenance", "band", "units", "coordinates"):
            spec = fixture()
            rec = spec["records"][0]
            if case == "duplicate":
                spec["records"].append(deepcopy(rec))
            elif case == "locale":
                rec["localized"][0]["locale"] = "zh-Hant-TW"
            elif case == "epoch":
                rec["astrometry"]["epoch"] = "2000"
            elif case == "motion":
                rec["provenance"]["proper_motion_ra_mas_year"]["method"] = "untagged"
            elif case == "unmapped":
                rec["sourceRecord"] = "unknown"
            elif case == "provenance":
                del rec["provenance"]["ra_degrees"]
            elif case == "band":
                del rec["astrometry"]["photometric_band"]
            elif case == "units":
                rec["astrometry"]["distance"] = 12
            else:
                rec["astrometry"]["ra_degrees"] = 360
            with self.subTest(case=case), self.assertRaises(ValueError):
                self.create(case, spec)
            self.assertFalse((self.root/case).exists())

    def test_precise_catalog_suffix_and_reviewed_crosswalk(self):
        self.assertEqual(ci.designation("NGC","00224"), "224")
        self.assertEqual(ci.designation("IC","00224A"), "224a")
        with self.assertRaises(ValueError):
            ci.designation("HIP","42A")
        spec = fixture()
        linked = "fixture:second-source"
        spec["sources"].append(linked)
        spec["identity_ledger"].append(dict(sourceID=linked, sourceRecord="independent-row",
                                             objectID="fixture:deep-sky", evidence="Synthetic reviewed identity"))
        spec["records"][2]["claims"].append(dict(namespace="M",number="012",review="verified",
                                                  evidence="Synthetic reviewed identity",
                                                  sourceID=linked, sourceRecord="independent-row"))
        self.create(spec=spec)
        with closing(ci.sqlite_connect(self.root/"out/catalog.sqlite")) as db:
            self.assertEqual(db.execute("SELECT object_id FROM identifier_resolution WHERE namespace='M'").fetchone(),
                             ("fixture:deep-sky",))

    def test_measurement_provenance_tracks_independent_source(self):
        spec = fixture()
        other = "fixture:second-source"
        spec["sources"].append(other)
        spec["identity_ledger"].append(dict(sourceID=other, sourceRecord="reviewed-row",
                                             objectID="fixture:star-a", evidence="Synthetic identity"))
        parallax = spec["records"][0]["provenance"]["parallax_mas"]
        parallax.update(sourceID=other, sourceRecord="unreviewed")
        with self.assertRaisesRegex(ValueError, "measurement has no reviewed ledger binding"):
            self.create("invalid", spec)
        parallax["sourceRecord"] = "reviewed-row"
        self.create(spec=spec)
        with closing(ci.sqlite_connect(self.root/"out/catalog.sqlite")) as db:
            self.assertEqual(db.execute("SELECT source_id,source_record FROM field_provenance WHERE field='parallax_mas'").fetchone(),
                             (other, "reviewed-row"))

    def test_catalog_fetch_checks_scope_and_never_overwrites(self):
        raw = b"synthetic,data\n"
        sample = self.root / "temporary"
        sample.write_bytes(raw)
        size, sha = sources.file_receipt(sample)
        row = dict(self.registry["openngc-main"], raw_size=size, artifact_sha256=sha)
        response = io.BytesIO(raw)
        response.geturl = lambda: "https://example.org/approved-fixture.csv"
        opener = Mock()
        opener.open.return_value = response
        target = self.root / "download"
        with self.assertRaisesRegex(ValueError, "not authorized"):
            fetch.acquire(row, target, opener=opener)
        opener.open.assert_not_called()
        self.assertEqual(fetch.acquire(row, target, review=True, opener=opener), (size, sha))
        with self.assertRaisesRegex(ValueError, "already exists"):
            fetch.acquire(row, target, review=True, opener=opener)
        self.assertEqual(target.read_bytes(), raw)
        self.assertFalse(list(self.root.glob(".starry-source-*")))

    def test_catalog_fetch_rejects_insecure_redirect_or_bad_bytes(self):
        row = dict(self.registry["openngc-main"], raw_size=6)
        for url, raw, message in (("http://example.org/a", b"test", "redirected"),
                                  ("https://example.org/a", b"too long", "exceeded"),
                                  ("https://example.org/a", b"false", "SHA-256")):
            with self.subTest(message=message):
                opener = Mock()
                response = io.BytesIO(raw)
                response.geturl = lambda: url
                opener.open.return_value = response
                target = self.root / "download"
                with self.assertRaisesRegex(ValueError, message):
                    fetch.acquire(row, target, review=True, opener=opener)
                self.assertFalse(target.exists())
                self.assertFalse(list(self.root.glob(".starry-source-*")))

    def test_existing_file_and_user_database_preserved(self):
        directory = self.root/"existing"
        directory.mkdir()
        database = directory/"catalog.sqlite"
        sql = ci.ROOT/"Core/Storage/SQL"
        with closing(sqlite3.connect(database)) as db:
            for version in (1,2,3):
                db.executescript((sql/f"user-v{version}.sql").read_text())
        before = database.read_bytes()
        with self.assertRaises(FileExistsError):
            self.create("existing")
        self.assertEqual(database.read_bytes(), before)
        with closing(ci.sqlite_connect(database)) as db, self.assertRaisesRegex(ValueError, "wrong SQLite"):
            ci.verify_sqlite(db)
        self.assertEqual(database.read_bytes(), before)

    def test_manifest_mismatch_and_corrupted_database_rejected(self):
        a = self.create()
        path = self.root/"out"
        manifest = path/"CATALOG_MANIFEST.json"
        altered = {**a, "objectCounts": {"star":5}}
        manifest.write_text(json.dumps(altered))
        with self.assertRaisesRegex(ValueError,"semantic digest or counts"):
            ci.validate_directory(path,self.registry)
        manifest.write_text(json.dumps(a))
        db = path/"catalog.sqlite"
        db.write_bytes(b"Not SQLite")
        with self.assertRaisesRegex(ValueError,"checksum|SHA-256"):
            ci.validate_directory(path,self.registry)

    def test_unresolved_source_and_untrusted_manifest_cannot_ship(self):
        spec = {**fixture(), "scope":"operational", "sources":["hyg-v44"]}
        fake_raw = self.root/"not-inspected"
        with self.assertRaisesRegex(ValueError,"distribution grant"):
            ci.build(spec,self.root/"ship",self.registry,{"hyg-v44":fake_raw})
        self.assertFalse((self.root/"ship").exists())
        self.create()
        out = self.root/"out"
        trusted = sources.file_receipt(out/"CATALOG_MANIFEST.json")[1]
        with self.assertRaisesRegex(ValueError,"trusted manifest"):
            ci.validate_directory(out,self.registry,production=True)
        with self.assertRaisesRegex(ValueError,"production scope"):
            ci.validate_directory(out,self.registry,production=True,expected_manifest_sha=trusted)

    def test_manifest_scope_and_counts_are_strict(self):
        manifest = self.create()
        for changes in ({"fileSHA256":"x"*64},{"validUntil":"2025-01-01T00:00:00Z"},
                        {"aliasCount":True},{"production":True},{"review":"verified"}):
            with self.subTest(changes=changes), self.assertRaises(ValueError):
                ci.validate_manifest({**manifest, **changes})


class SourceAuditTests(unittest.TestCase):
    def setUp(self):
        self.context = tempfile.TemporaryDirectory()
        self.addCleanup(self.context.cleanup)
        self.root = Path(self.context.name)

    def test_registry_approved_needs_facts_and_nonapproved_cannot_claim_grant(self):
        registry = sources.load_json(ci.REGISTRY)
        index = sources.validate_registry(registry)
        self.assertEqual(len(index), len(registry["sources"]))
        row = next(s for s in registry["sources"] if s["source_id"] == "hyg-v44")
        row["review_status"] = "APPROVED_WITH_CONDITIONS"
        with self.assertRaisesRegex(ValueError,"incomplete distribution approval"):
            sources.validate_registry(registry)
        row["review_status"] = "REVIEW_PENDING"
        row["approved_fields"] = ["object"]
        with self.assertRaisesRegex(ValueError,"unapproved source contains a grant"):
            sources.validate_registry(registry)

    def test_pinned_bytes_wrong_signatures_and_gzip_crc(self):
        path = self.root/"raw.csv.gz"
        path.write_bytes(gzip.compress(b"id,ra\n42,12\n",mtime=0))
        size, sha = sources.file_receipt(path)
        pin = {"source_id":"fixture", "artifact_sha256":sha, "raw_size":size, "raw_format":"csv+gzip"}
        self.assertEqual(sources.check_raw(path,pin),(size,sha))
        path.write_bytes(path.read_bytes()[:-4])
        with self.assertRaisesRegex(ValueError,"SHA"):
            sources.check_raw(path,pin)
        with self.assertRaises(EOFError):
            list(sources.csv_rows(path,["id","ra"],compressed=True))
        for b, reason in ((b"version https://git-lfs.github.com/spec/v1\n","Git LFS"),
                          (b"<!doctype html>","HTML"),(b"data","gzip")):
            path.write_bytes(b)
            with self.assertRaisesRegex(ValueError,reason):
                sources.check_raw(path,pin)

    def test_invalid_schema_and_encoding(self):
        p = self.root/"input.csv"
        for raw, reason in ((b"id,label\n1,a,b\n","missing or extra"),(b"unknown,id\n1,2\n","schema"),
                            (b"id,label\n1,\xff\n","decode")):
            p.write_bytes(raw)
            with self.subTest(raw=raw), self.assertRaisesRegex(ValueError,reason):
                list(sources.csv_rows(p,["id","label"]))
        p.write_text('{"a":1,"a":2}')
        with self.assertRaisesRegex(ValueError,"duplicate"):
            sources.load_json(p)

    def test_ra_hours_dec_negative_zero_null_and_sentinel(self):
        self.assertEqual(sources.ra_hours_to_degrees("12.5"),187.5)
        self.assertAlmostEqual(sources.sexagesimal("23:59:59",ra=True),359.9958333333)
        self.assertEqual(sources.sexagesimal("-00:30:00"),-0.5)
        self.assertIsNone(sources.hyg_distance("100000"))
        self.assertIsNone(sources.hyg_distance(""))
        for invalid in ("0","-1","NaN","Inf"):
            with self.subTest(invalid=invalid), self.assertRaises(ValueError):
                sources.hyg_distance(invalid)
        for invalid, ra in (("24:00:00",True),("-00:00:00",True),("-90:00:01",False),("+30:60:00",False)):
            with self.subTest(invalid=invalid), self.assertRaises(ValueError):
                sources.sexagesimal(invalid,ra=ra)

    def test_hyg_parallel_coordinate_and_proper_motion_issue_reporting(self):
        path = self.root/"fixture.csv.gz"
        with gzip.open(path,"wt",encoding="utf-8",newline="") as f:
            writer = csv.DictWriter(f,fieldnames=sources.HYG_COLUMNS)
            writer.writeheader()
            writer.writerow(dict(id="0",proper="Sol"))
            writer.writerow(dict(id="10",ra="1",dec="0",rarad="1",decrad="0",dist="100000",
                                 pmra="20",pmrarad="0",pmdec="0",pmdecrad="0",comp_primary="10"))
        audit = sources.audit_hyg(path)
        self.assertEqual(audit["non_solar_rows"],1)
        self.assertEqual(audit["coordinate_representation_conflicts"],1)
        self.assertEqual(audit["proper_motion_representation_conflicts"],1)
        self.assertEqual(audit["distance_sentinel"],1)


if __name__ == "__main__":
    unittest.main()
