#!/usr/bin/env python3
"""Developer-only build and verification of catalog v1. All build commands are offline."""

import argparse
import csv
import hashlib
import json
import os
import re
import sqlite3
import tempfile
import unicodedata
from contextlib import closing
from datetime import datetime
from pathlib import Path

from catalog_sources import (
    APPROVED, ID, ROOT, SHA256, audit_hyg, audit_openngc, canonical, check_raw,
    file_receipt, load_json, number, require, validate_registry,
)

SQL = ROOT / "Core/Storage/SQL/catalog-v1.sql"
REGISTRY = ROOT / "data/SOURCE_REGISTRY.json"
LOCALES = ROOT / "localization/LOCALE_MANIFEST.json"
GENERATOR = "starry-catalog/1"
REVIEWS = {"MISSING", "DRAFT", "AUTOMATED_VALIDATED", "REVIEW_PENDING", "REVIEWED"}
KINDS = set("star deepSky constellation sun moon planet naturalSatellite meteorShower comet minorPlanet artificialSatellite phenomenon".split())
ASTROMETRY = ("frame epoch ra_degrees dec_degrees proper_motion_ra_mas_year proper_motion_dec_mas_year "
              "parallax_mas distance distance_unit distance_uncertainty visual_magnitude photometric_band "
              "absolute_magnitude angular_major_arcseconds angular_minor_arcseconds physical_major_size physical_size_unit").split()
FRAMES = {"ICRS", "FK5", "FK4"}
BANDS = {"V", "B", "U", "R", "I", "J", "H", "K", "Hp", "G", "BP", "RP"}
# Exactly the namespaces whose decimal stripping and suffix rules can be specified at DATA-01.
DESIGNATION = {"HIP": 0, "HD": 0, "HR": 0, "M": 0, "NGC": 1, "IC": 1}


def objects(value, required, optional=()):
    require(isinstance(value, dict) and set(required) <= value.keys() <= set(required) | set(optional),
            "missing or unknown required field")
    return value


def identifier(value):
    require(isinstance(value, str) and ID.fullmatch(value), "invalid stable identifier")
    return value


def text(value):
    require(isinstance(value, str) and value.strip() and not any(
        unicodedata.category(c) in {"Cc", "Cs"} and c not in "\n\t" for c in value), "invalid or empty text")
    return value


def sequence(value):
    require(isinstance(value, list), "expected JSON array")
    return value


def epoch(value, frame):
    value = text(value)
    require(re.fullmatch(r"[JB][0-9]{4}(?:\.[0-9]{1,9})?", value) and frame in FRAMES,
            "invalid explicitly framed epoch")
    require(value.startswith("B" if frame == "FK4" else "J"), "epoch does not match frame convention")
    return value


def utc(value):
    require(isinstance(value, str) and re.fullmatch(r"[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}Z", value),
            "expected UTC date and time")
    return datetime.fromisoformat(value.replace("Z", "+00:00"))


def designation(namespace, raw):
    require(namespace in DESIGNATION and isinstance(raw, str), "unsupported designation namespace")
    match = re.fullmatch(r"([0-9]{1,12})([A-Za-z]?)", raw)
    require(match is not None and (not match[2] or DESIGNATION[namespace]), "invalid catalog number")
    value = int(match[1])
    require(value > 0 and (namespace != "M" or value <= 110), "catalog number outside domain")
    return str(value) + match[2].lower()


def science(fields):
    objects(fields, (), ASTROMETRY)
    normal = dict.fromkeys(ASTROMETRY)
    for field, value in fields.items():
        if value is None:
            continue
        if field in {"frame", "epoch", "distance_unit", "photometric_band", "physical_size_unit"}:
            normal[field] = text(value)
        else:
            require(type(value) in {int, float}, f"{field}: measurement is not a JSON number")
            normal[field] = number(value)
    ra, dec = normal["ra_degrees"], normal["dec_degrees"]
    require((ra is None) == (dec is None), "coordinate pair required")
    require((normal["frame"] is None) == (normal["epoch"] is None), "frame and epoch are a pair")
    if normal["frame"] is not None:
        epoch(normal["epoch"], normal["frame"])
    if ra is not None:
        require(0 <= ra < 360 and -90 <= dec <= 90 and normal["frame"] is not None, "invalid astrometry coordinate")
    for field, unit, vocabulary in (("distance", "distance_unit", {"pc", "au", "ly", "km"}),
                                    ("physical_major_size", "physical_size_unit", {"pc", "au", "ly", "km"}),
                                    ("visual_magnitude", "photometric_band", BANDS)):
        require((normal[field] is None) == (normal[unit] is None) and
                (normal[unit] is None or normal[unit] in vocabulary), f"{field}: invalid or missing unit")
    if normal["distance_uncertainty"] is not None:
        require(normal["distance"] is not None, "distance uncertainty without distance")
    for field in ("distance", "distance_uncertainty", "angular_major_arcseconds", "angular_minor_arcseconds",
                  "physical_major_size"):
        require(normal[field] is None or normal[field] >= 0, f"{field}: negative physical measurement")
    require(normal["distance"] != 0.0, "distance cannot use zero for missing")
    require((normal["proper_motion_ra_mas_year"] is None) == (normal["proper_motion_dec_mas_year"] is None),
            "proper motion requires both components")
    # A negative measured parallax is legitimate. Converting it to a distance is a separate decision.
    return normal


def approved_source(row, production):
    if production:
        require(row is not None and row["review_status"] in APPROVED and row["delivery_approval"],
                "no verified commercial app-bundle distribution grant for source")


def permitted(row, field, production):
    approved_source(row, production)
    if production:
        require(field in row["approved_fields"], f"{row['source_id']}: field {field} is not approved")


def input_receipts(spec, registry, raw, production):
    declarations = sequence(spec["sources"])
    result = {}
    for source_id in declarations:
        identifier(source_id)
        require(source_id not in result, f"duplicate source declaration {source_id}")
        if spec["scope"] == "synthetic":
            require(source_id.startswith("fixture:"), "synthetic build expects isolated fixture provenance")
            result[source_id] = None
        else:
            require(source_id in registry and source_id in raw, f"{source_id}: missing pinned source input")
            row = registry[source_id]
            approved_source(row, production)
            check_raw(raw[source_id], row)
            result[source_id] = row
    require(result and (spec["scope"] == "synthetic" and not raw or set(raw) == set(result)),
            "raw receipts must correspond exactly to declared sources")
    return result


def sqlite_connect(path, writable=False):
    connection = sqlite3.connect(path if writable else Path(path).resolve().as_uri() + "?mode=ro",
                                 uri=not writable)
    connection.execute("PRAGMA trusted_schema=OFF")
    connection.execute("PRAGMA foreign_keys=ON")
    return connection


def insert_rows(db, spec, sources, production):
    locales = {item["id"] for item in load_json(LOCALES)["locales"]}
    for source_id, row in sorted(sources.items()):
        values = ((source_id, row["dataset_name"], row["source_url"], row["version"],
                   row["license_identifier"] or "Unknown", row["attribution"] or row["publisher"]) if row else
                  (source_id, "Synthetic data test", "urn:starry:fixture", "1", "Project-generated fixture", "Starry"))
        db.execute("INSERT INTO source VALUES (?,?,?,?,?,?)", values)
    ledger = {}
    seen_targets = set()
    for link in sequence(spec["identity_ledger"]):
        objects(link, ("sourceID", "sourceRecord", "objectID", "evidence"))
        key = identifier(link["sourceID"]), text(link["sourceRecord"])
        oid = identifier(link["objectID"])
        require(key[0] in sources and key not in ledger, "duplicate or undeclared source identity")
        ledger[key] = oid, text(link["evidence"])
        seen_targets.add(oid)

    claims = {}
    seen = set()
    used_locales = set()
    rows = sequence(spec["records"])
    for record in rows:
        objects(record, ("id", "kind", "sourceID", "sourceRecord"),
                ("astrometry", "provenance", "claims", "localized", "movingModels"))
        oid, kind = identifier(record["id"]), record["kind"]
        source_id, source_record = identifier(record["sourceID"]), text(record["sourceRecord"])
        key = source_id, source_record
        require(kind in KINDS and oid not in seen and key in ledger and ledger[key][0] == oid,
                "invalid kind or duplicate/unmapped object")
        if production:
            require(not oid.startswith("fixture:") and not source_record.startswith("fixture:"), "fixture ID in production")
        source = sources[source_id]
        permitted(source, "object", production)
        seen.add(oid)
        db.execute("INSERT INTO object VALUES (?,?,?)", (oid, kind, source_id))
        audit = record.get("provenance", {})
        if "astrometry" in record:
            normalized = science(record["astrometry"])
            q = ",".join("?" for _ in range(len(ASTROMETRY)+1))
            db.execute(f"INSERT INTO astrometry VALUES ({q})", (oid, *(normalized[k] for k in ASTROMETRY)))
            numeric = {k for k in ASTROMETRY if isinstance(normalized[k], float)}
            require(isinstance(audit, dict) and set(audit) == numeric, "each numeric field needs exactly one provenance entry")
            for axis in ("frame", "epoch", "distance_unit", "photometric_band", "physical_size_unit"):
                if normalized[axis] is not None:
                    permitted(source, axis, production)
            for field, note in sorted(audit.items()):
                objects(note, ("method",), ("uncertainty", "sourceID", "sourceRecord"))
                field_source = identifier(note.get("sourceID", source_id))
                field_record = text(note.get("sourceRecord", source_record))
                field_key = field_source, field_record
                require(field_key in ledger and ledger[field_key][0] == oid, "measurement has no reviewed ledger binding")
                permitted(sources[field_source], field, production)
                method = text(note["method"])
                if field == "proper_motion_ra_mas_year":
                    require(method in {"mu-alpha-cos-delta", "d-alpha-dt"}, "RA proper-motion convention missing")
                uncertainty = text(note["uncertainty"]) if note.get("uncertainty") is not None else None
                db.execute("INSERT INTO field_provenance VALUES (?,?,?,?,?,?)",
                           (oid, field, field_source, field_record, method, uncertainty))
        else:
            require(not audit, "provenance without measurements")

        for item in sequence(record.get("claims", [])):
            objects(item, ("namespace", "number", "review", "evidence"), ("sourceID", "sourceRecord"))
            claim_source = item.get("sourceID", source_id)
            claim_record = item.get("sourceRecord", source_record)
            claim_key = identifier(claim_source), text(claim_record)
            require(claim_key in ledger and ledger[claim_key][0] == oid, "claim has no reviewed ledger binding")
            permitted(sources[claim_source], "identifier_claim", production)
            ns, raw_number, state = item["namespace"], item["number"], item["review"]
            norm = designation(ns, raw_number)
            require(state in {"unresolved", "verified", "rejected"}, "invalid claim review")
            evidence = text(item["evidence"])
            db.execute("INSERT INTO identifier_claim VALUES (?,?,?,?,?,?,?)",
                       (ns, norm, raw_number, oid, claim_source, state, evidence))
            if state != "rejected":
                claims.setdefault((ns, norm), []).append((oid, claim_source, state, evidence))

        for entry in sequence(record.get("localized", [])):
            permitted(source, "localized_text", production)
            objects(entry, ("locale", "translationReview", "scientificReview", "citation"),
                    ("commonName", "localName", "beginner", "expert", "aliases"))
            locale, translation, scientific = entry["locale"], entry["translationReview"], entry["scientificReview"]
            require(locale in locales and translation in REVIEWS and scientific in REVIEWS, "invalid locale or review")
            if production:
                require(translation == scientific == "REVIEWED", "production localized data is not reviewed")
            if locale not in used_locales:
                db.execute("INSERT INTO locale VALUES (?)", (locale,))
                used_locales.add(locale)
            copy = [text(entry[k]) if entry.get(k) is not None else None
                    for k in ("commonName", "localName", "beginner", "expert")]
            db.execute("INSERT INTO localized_text VALUES (?,?,?,?,?,?,?,?,?,?,?)",
                       (oid, locale, *copy, translation, scientific, source["version"] if source else "1",
                        source_id, text(entry["citation"])))
            for alias in sequence(entry.get("aliases", [])):
                permitted(source, "alias", production)
                objects(alias, ("spelling", "searchKey"))
                # ICU/StarryCore produces the locale-specific key. DATA-07 verifies it independently.
                require(not production, "production aliases require the DATA-07 Swift/ICU conformance gate")
                db.execute("INSERT INTO alias VALUES (?,?,?,?,?,?)",
                           (locale, text(alias["searchKey"]), oid, text(alias["spelling"]), source_id, translation))

        for model in sequence(record.get("movingModels", [])):
            permitted(source, "moving_model", production)
            objects(model, ("name", "reference", "frame", "epoch", "timeScale", "validFrom", "validUntil"))
            lo, hi = utc(model["validFrom"]), utc(model["validUntil"])
            require(lo < hi and model["timeScale"] in {"TT", "TDB", "UTC", "UT1", "TAI"}, "invalid model interval or scale")
            db.execute("INSERT INTO moving_model VALUES (?,?,?,?,?,?,?,?,?)",
                       (oid, text(model["name"]), text(model["reference"]), model["frame"],
                        epoch(model["epoch"], model["frame"]), model["timeScale"], lo.timestamp(), hi.timestamp(), source_id))
    require(seen_targets == seen, "unmatched identity ledger")
    require(seen, "catalog requires at least one object")
    for (source_id, source_record), (oid, evidence) in sorted(ledger.items()):
        permitted(sources[source_id], "identity", production)
        require(not production or not source_record.startswith("fixture:"), "fixture source record in production")
        db.execute("INSERT INTO field_provenance VALUES (?,?,?,?,?,NULL)",
                   (oid, "identity", source_id, source_record, evidence))
    for (ns, norm), matches in sorted(claims.items()):
        distinct = {item[0] for item in matches}
        if len(distinct) > 1:
            db.execute("INSERT INTO identifier_resolution VALUES (?,?,?,NULL,NULL,?)",
                       (ns, norm, "ambiguous", "Multiple unrejected object claims"))
        else:
            verified = sorted(item for item in matches if item[2] == "verified")
            if verified:
                oid, source_id, _, evidence = verified[0]
                db.execute("INSERT INTO identifier_resolution VALUES (?,?,?,?,?,?)",
                           (ns, norm, "resolved", oid, source_id, evidence))


def schema_rows(db):
    return db.execute("SELECT type,name,tbl_name,sql FROM sqlite_master "
                      "WHERE name NOT LIKE 'sqlite_%' ORDER BY type,name").fetchall()


def verify_sqlite(db):
    require(db.execute("PRAGMA application_id").fetchone() == (1398031171,) and
            db.execute("PRAGMA user_version").fetchone() == (1,), "wrong SQLite application or schema version")
    require(db.execute("PRAGMA journal_mode").fetchone() == ("delete",), "catalog must use rollback journal mode")
    with closing(sqlite3.connect(":memory:")) as expected:
        expected.executescript(SQL.read_text(encoding="utf-8"))
        require(schema_rows(db) == schema_rows(expected), "catalog v1 tables, constraints or indexes differ")
    require(db.execute("PRAGMA integrity_check").fetchall() == [("ok",)], "SQLite integrity_check failed")
    require(not db.execute("PRAGMA foreign_key_check").fetchone(), "SQLite foreign_key_check failed")
    require(not db.execute("""SELECT 1 FROM identifier_resolution r
        WHERE r.status='resolved' AND (
          NOT EXISTS (SELECT 1 FROM identifier_claim c WHERE c.namespace=r.namespace AND
            c.normalized=r.normalized AND c.object_id=r.object_id AND c.source_id=r.source_id AND c.review='verified')
          OR EXISTS (SELECT 1 FROM identifier_claim c WHERE c.namespace=r.namespace AND c.normalized=r.normalized
            AND c.object_id<>r.object_id AND c.review<>'rejected')
        )""").fetchone(), "unsafe identifier resolution")


def catalog_stats(db):
    digest = hashlib.sha256()
    for _, table, _, _ in (row for row in schema_rows(db) if row[0] == "table"):
        # Table names come only from the schema compared to the repository DDL.
        columns = db.execute(f'PRAGMA table_info("{table}")').fetchall()
        primary = sorted((row for row in columns if row[5]), key=lambda row: row[5])
        order = ",".join('"' + row[1] + '"' for row in primary)
        digest.update((table + "\n").encode())
        for record in db.execute(f'SELECT * FROM "{table}" ORDER BY {order}'):
            digest.update((canonical(record) + "\n").encode())
    return (digest.hexdigest(), dict(db.execute("SELECT kind,count(*) FROM object GROUP BY kind")),
            dict(db.execute("SELECT locale_id,count(*) FROM localized_text GROUP BY locale_id")),
            db.execute("SELECT count(*) FROM alias").fetchone()[0])


def verify_production_fields(db, sources):
    for table in ("object", "identifier_claim", "localized_text", "moving_model"):
        for source, in db.execute(f"SELECT DISTINCT source_id FROM {table}"):
            permitted(sources[source], table, True)
    require(not db.execute("SELECT 1 FROM object WHERE substr(id, 1, 8) = 'fixture:'").fetchone()
            and not db.execute("SELECT 1 FROM field_provenance WHERE substr(source_record, 1, 8) = 'fixture:'").fetchone(),
            "synthetic identity in production catalog")
    require(not db.execute("SELECT 1 FROM alias").fetchone(),
            "production aliases require the DATA-07 Swift/ICU conformance gate")
    require(not db.execute("""SELECT 1 FROM localized_text
        WHERE translation_review<>'REVIEWED' OR scientific_review<>'REVIEWED'""").fetchone(),
        "production localized data is not reviewed")
    for sid, field in db.execute("SELECT DISTINCT source_id,field FROM field_provenance"):
        permitted(sources[sid], field, True)
    require(not db.execute("""SELECT 1 FROM object o WHERE NOT EXISTS (
        SELECT 1 FROM field_provenance p WHERE p.object_id=o.id AND p.field='identity')""").fetchone(),
        "production object is missing identity evidence")
    axes = ("frame", "epoch", "distance_unit", "photometric_band", "physical_size_unit")
    for field in axes:
        for sid, in db.execute(f"""SELECT DISTINCT o.source_id FROM astrometry a JOIN object o ON a.object_id=o.id
            WHERE a.{field} IS NOT NULL"""):
            permitted(sources[sid], field, True)
    for field in set(ASTROMETRY) - set(axes):
        require(not db.execute(f"""SELECT 1 FROM astrometry a WHERE a.{field} IS NOT NULL AND NOT EXISTS (
            SELECT 1 FROM field_provenance p WHERE p.object_id=a.object_id AND p.field=?)""", (field,)).fetchone(),
            f"production measurement is missing {field} provenance")


def sources_manifest(sources):
    return [dict(id=source_id, name=row["dataset_name"], origin=row["source_url"], version=row["version"],
                 license=row["license_identifier"] or "Unknown", attribution=row["attribution"] or row["publisher"],
                 artifactSHA256=row["artifact_sha256"], reviewStatus=row["review_status"],
                 deliveryApproval=row["delivery_approval"]) if row is not None else
            dict(id=source_id,name="Synthetic data test",origin="urn:starry:fixture",version="1",
                 license="Project-generated fixture",attribution="Starry",artifactSHA256=None,
                 reviewStatus="REFERENCE_ONLY",deliveryApproval=None)
            for source_id, row in sorted(sources.items())]


def validate_manifest(manifest):
    fields = ("schemaVersion dataVersion createdUTC sources fileSHA256 generatorVersion objectCounts review scope "
              "restrictions production fileSize sqliteVersion normalizedSHA256 normalizedInputSHA256 localeCounts "
              "aliasCount integrity validUntil policies").split()
    objects(manifest, fields)
    require(type(manifest["schemaVersion"]) is int and manifest["schemaVersion"] == 1
            and manifest["generatorVersion"] == GENERATOR, "unsupported manifest version")
    require(type(manifest["production"]) is bool and manifest["scope"] in {"synthetic", "reference", "operational"},
            "invalid manifest scope")
    expected = {"synthetic": "synthetic", "reference": "pending", "operational": "verified"}
    require(manifest["review"] == expected[manifest["scope"]] and
            manifest["production"] == (manifest["scope"] == "operational"), "production scope and review differ")
    created = utc(manifest["createdUTC"])
    if manifest["validUntil"] is not None:
        require(utc(manifest["validUntil"]) > created, "invalid manifest validity")
    for field in ("fileSHA256", "normalizedSHA256", "normalizedInputSHA256"):
        require(isinstance(manifest[field], str) and SHA256.fullmatch(manifest[field]), "invalid manifest SHA-256")
    require(type(manifest["fileSize"]) is int and manifest["fileSize"] > 0 and
            type(manifest["aliasCount"]) is int and manifest["aliasCount"] >= 0 and
            manifest["integrity"] == "ok", "invalid manifest size or integrity")
    locales = {item["id"] for item in load_json(LOCALES)["locales"]}
    for field, keys in (("objectCounts", KINDS), ("localeCounts", locales)):
        counts = manifest[field]
        require(isinstance(counts, dict) and set(counts) <= keys and
                all(type(value) is int and value > 0 for value in counts.values()), f"invalid {field}")
    require(manifest["objectCounts"], "manifest declares zero objects")
    for field in ("dataVersion", "sqliteVersion"):
        text(manifest[field])
    for field in ("restrictions", "policies"):
        for item in sequence(manifest[field]):
            text(item)
    require(manifest["policies"], "missing normalization and exclusion policy")
    seen = set()
    approved = sequence(manifest["sources"])
    require(approved, "manifest has no sources")
    for row in approved:
        objects(row, ("id", "name", "origin", "version", "license", "attribution", "artifactSHA256",
                      "reviewStatus", "deliveryApproval"))
        sid = identifier(row["id"])
        require(sid not in seen, "duplicate manifest source")
        seen.add(sid)
        for k in ("name", "origin", "version", "license", "attribution"):
            text(row[k])
        if manifest["scope"] != "synthetic":
            require(isinstance(row["artifactSHA256"], str) and SHA256.fullmatch(row["artifactSHA256"]),
                    "source manifest has no verified raw checksum")
        if manifest["production"]:
            require(row["reviewStatus"] in APPROVED and row["deliveryApproval"], "unapproved source in manifest")


def validate_directory(output, registry, production=False, expected_manifest_sha=None):
    path = Path(output)
    manifest_path = path / "CATALOG_MANIFEST.json"
    if production:
        require(isinstance(expected_manifest_sha, str) and SHA256.fullmatch(expected_manifest_sha) and
                file_receipt(manifest_path)[1] == expected_manifest_sha,
                "production requires the independently trusted manifest checksum")
    manifest = load_json(manifest_path)
    validate_manifest(manifest)
    require(manifest["production"] == production, "fixture or manifest production scope did not match")
    require(not any((path / ("catalog.sqlite" + ext)).exists() for ext in ("-wal", "-shm", "-journal")),
            "catalog has SQLite sidecars")
    db_path = path / "catalog.sqlite"
    require(file_receipt(db_path) == (manifest["fileSize"], manifest["fileSHA256"]), "catalog size or SHA-256 mismatch")
    trusted = {}
    for row in manifest["sources"]:
        sid = row["id"]
        if manifest["scope"] == "synthetic":
            require(sid.startswith("fixture:"), "fixture manifest source is not isolated")
            trusted[sid] = None
        else:
            require(sid in registry, "catalog source is not registered")
            trusted[sid] = registry[sid]
            approved_source(trusted[sid], production)
    require(manifest["sources"] == sources_manifest(trusted), "manifest source receipt differs from registry")
    with closing(sqlite_connect(db_path)) as db:
        verify_sqlite(db)
        digest, kinds, locales, aliases = catalog_stats(db)
        source_columns = db.execute("SELECT id,title,origin,version,license,attribution FROM source ORDER BY id").fetchall()
        expected_sources = [(r["id"],r["name"],r["origin"],r["version"],r["license"],r["attribution"])
                            for r in manifest["sources"]]
        require(source_columns == expected_sources, "SQLite sources do not match manifest")
        require((digest, kinds, locales, aliases) == (manifest["normalizedSHA256"], manifest["objectCounts"],
                manifest["localeCounts"], manifest["aliasCount"]), "SQLite semantic digest or counts differ from manifest")
        if production:
            verify_production_fields(db, trusted)
    return manifest


def build(spec, output, registry, raw):
    objects(spec, ("scope", "version", "createdUTC", "sources", "identity_ledger", "records", "policies"),
            ("validUntil",))
    require(spec["scope"] in {"synthetic", "reference", "operational"}, "invalid build scope")
    production = spec["scope"] == "operational"
    utc(spec["createdUTC"])
    text(spec["version"])
    for policy in sequence(spec["policies"]):
        text(policy)
    sources = input_receipts(spec, registry, raw, production)
    output = Path(output)
    output.mkdir(exist_ok=False)
    try:
        with tempfile.TemporaryDirectory(dir=output) as staging:
            directory = Path(staging)
            db_path = directory / "catalog.sqlite"
            with closing(sqlite_connect(db_path, writable=True)) as db:
                db.execute("PRAGMA journal_mode=DELETE")
                db.executescript(SQL.read_text(encoding="utf-8"))
                with db:
                    insert_rows(db, spec, sources, production)
                verify_sqlite(db)
                digest, counts, locales, aliases = catalog_stats(db)
            size, sha = file_receipt(db_path)
            restrictions = sorted({item for row in sources.values() if row for item in row["restrictions"]})
            if not production:
                restrictions.append("Development validation only")
            manifest = dict(schemaVersion=1, dataVersion=spec["version"], createdUTC=spec["createdUTC"],
                sources=sources_manifest(sources), fileSHA256=sha, generatorVersion=GENERATOR, objectCounts=counts,
                review={"synthetic":"synthetic", "reference":"pending", "operational":"verified"}[spec["scope"]],
                scope=spec["scope"], restrictions=restrictions, production=production, fileSize=size,
                sqliteVersion=sqlite3.sqlite_version, normalizedSHA256=digest, localeCounts=locales, aliasCount=aliases,
                normalizedInputSHA256=hashlib.sha256(canonical(spec).encode()).hexdigest(),
                integrity="ok", validUntil=spec.get("validUntil"), policies=spec["policies"])
            target = "CATALOG_MANIFEST.json"
            (directory / target).write_text(json.dumps(manifest, ensure_ascii=False, indent=2)+"\n", encoding="utf-8")
            validate_directory(directory, registry, production=production,
                               expected_manifest_sha=file_receipt(directory / target)[1] if production else None)
            os.replace(db_path, output / db_path.name)
            os.replace(directory / target, output / target)
        return manifest
    except Exception:
        for fn in ("CATALOG_MANIFEST.json", "catalog.sqlite"):
            (output / fn).unlink(missing_ok=True)
        output.rmdir()
        raise


def raw_arguments(values):
    result = {}
    for pair in values:
        key, separator, path = pair.partition("=")
        require(separator and path and identifier(key) not in result, "expected distinct source_id=path argument")
        result[key] = Path(path)
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(required=True, dest="action")
    commands.add_parser("registry")
    audit = commands.add_parser("audit")
    audit.add_argument("--raw", action="append", default=[], required=True)
    create = commands.add_parser("build")
    create.add_argument("spec", type=Path)
    create.add_argument("output", type=Path)
    create.add_argument("--raw", action="append", default=[])
    verify = commands.add_parser("verify")
    verify.add_argument("output", type=Path)
    verify.add_argument("--production", action="store_true")
    verify.add_argument("--expected-manifest-sha256")
    args = parser.parse_args()
    try:
        registry = validate_registry(load_json(REGISTRY))
        if args.action == "registry":
            result = {k: row["review_status"] for k, row in sorted(registry.items())}
        elif args.action == "audit":
            raw = raw_arguments(args.raw)
            require(set(raw) == {"hyg-v44", "openngc-main", "openngc-addendum"}, "expected three selected source artifacts")
            receipts = {key: check_raw(path, registry[key]) for key, path in raw.items()}
            result = {"receipts": {k: dict(size=s, sha256=h, status=registry[k]["review_status"]) for k, (s, h) in receipts.items()},
                      "hyg": audit_hyg(raw["hyg-v44"]),
                      "openngc": audit_openngc({key: raw[key] for key in ("openngc-main", "openngc-addendum")}),
                      "published_rows": 0}
        elif args.action == "build":
            result = build(load_json(args.spec), args.output, registry, raw_arguments(args.raw))
        else:
            result = validate_directory(args.output, registry, production=args.production,
                                        expected_manifest_sha=args.expected_manifest_sha256)
    except (OSError, EOFError, UnicodeError, TypeError, ValueError, KeyError, OverflowError, csv.Error, sqlite3.Error) as error:
        parser.exit(1, f"Catalog validation failed: {error}\n")
    print(json.dumps(result, sort_keys=True, indent=2, ensure_ascii=False, allow_nan=False))


if __name__ == "__main__":
    main()
