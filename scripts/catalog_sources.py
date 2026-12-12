"""Pinned input receipts and offline astronomical source inventory."""

import csv
import gzip
import hashlib
import io
import json
import math
import re
from collections import Counter, defaultdict
from pathlib import Path
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parents[1]
STATUS = {"APPROVED_FOR_DISTRIBUTION", "APPROVED_WITH_CONDITIONS", "REFERENCE_ONLY",
          "REVIEW_PENDING", "BLOCKED", "REJECTED"}
APPROVED = {"APPROVED_FOR_DISTRIBUTION", "APPROVED_WITH_CONDITIONS"}
ID = re.compile(r"[A-Za-z0-9_.:-]{1,96}\Z")
SHA256 = re.compile(r"[a-f0-9]{64}\Z")
STAGE = re.compile(r"(?:DATA|DEV|QA|RELEASE)-[0-9]{2}\Z")
FIELDS = {"source_id", "dataset_name", "publisher", "source_url", "license_url", "license_identifier",
          "version", "commit_sha", "release_date", "retrieved_at", "artifact_url", "artifact_sha256",
          "raw_format", "raw_size", "field_provenance", "coordinate_frame", "coordinate_epoch", "units",
          "commercial_use", "redistribution", "modification", "attribution", "sharealike", "restrictions",
          "review_status", "approved_fields", "rejected_fields", "responsible_stage", "review_notes",
          "delivery_approval", "evidence_urls"}
HYG_COLUMNS = ("id hip hd hr gl bf proper ra dec dist pmra pmdec rv mag absmag spect ci x y z vx vy vz "
               "rarad decrad pmrarad pmdecrad bayer flam con comp comp_primary base lum var var_min var_max").split()
OPEN_COLUMNS = ("Name;Type;RA;Dec;Const;MajAx;MinAx;PosAng;B-Mag;V-Mag;J-Mag;H-Mag;K-Mag;SurfBr;Hubble;"
                "Pax;Pm-RA;Pm-Dec;RadVel;Redshift;Cstar U-Mag;Cstar B-Mag;Cstar V-Mag;M;NGC;IC;Cstar Names;"
                "Identifiers;Common names;NED notes;OpenNGC notes;Sources").split(";")
OPEN_TYPES = set("* ** *Ass OCl GCl Cl+N G GPair GTrpl GGroup PN HII DrkN EmN Neb RfN SNR Nova NonEx Dup Other".split())
OPEN_DSO_TYPES = OPEN_TYPES - {"*", "**", "Nova", "NonEx", "Dup", "Other"}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def unique_pairs(pairs):
    result = {}
    for key, value in pairs:
        require(key not in result, f"duplicate JSON key {key}")
        result[key] = value
    return result


def invalid_constant(value):
    raise ValueError(f"non-finite JSON literal {value}")


def load_json(path):
    with Path(path).open(encoding="utf-8") as handle:
        return json.load(handle, object_pairs_hook=unique_pairs, parse_constant=invalid_constant)


def canonical(value):
    return json.dumps(value, sort_keys=True, ensure_ascii=False, allow_nan=False, separators=(",", ":"))


def https(value):
    return isinstance(value, str) and urlsplit(value).scheme == "https" and bool(urlsplit(value).hostname) and (
        urlsplit(value).username is None and urlsplit(value).password is None)


def validate_registry(document):
    require(isinstance(document, dict) and set(document) == {"schema_version", "sources"} and
            type(document["schema_version"]) is int and document["schema_version"] == 1 and
            isinstance(document["sources"], list) and document["sources"], "invalid registry envelope")
    result = {}
    for row in document["sources"]:
        require(isinstance(row, dict) and set(row) == FIELDS, "wrong source registry fields")
        key = row["source_id"]
        require(isinstance(key, str) and ID.fullmatch(key) and key not in result, "invalid or duplicate source ID")
        require(all(isinstance(row[k], str) and row[k].strip() for k in ("dataset_name", "publisher", "review_notes")),
                f"{key}: missing descriptive metadata")
        for field in ("license_identifier", "version", "raw_format", "coordinate_frame", "coordinate_epoch",
                      "attribution", "sharealike"):
            require(row[field] is None or isinstance(row[field], str) and row[field].strip(),
                    f"{key}: invalid {field}")
        require(all(isinstance(row[field], dict) and all(
            isinstance(k, str) and k and isinstance(v, str) and v.strip() for k, v in row[field].items())
                    for field in ("field_provenance", "units")), f"{key}: invalid field mapping")
        for field in ("release_date", "retrieved_at"):
            from datetime import date
            if row[field] is not None:
                require(isinstance(row[field], str) and date.fromisoformat(row[field]).isoformat() == row[field],
                        f"{key}: invalid {field}")
        for field in ("commercial_use", "redistribution", "modification"):
            require(row[field] in {"yes", "conditional", "no", "unknown"}, f"{key}: invalid {field}")
        require(https(row["source_url"]) and all(row[field] is None or https(row[field])
                    for field in ("license_url", "artifact_url")), f"{key}: invalid URL")
        require(isinstance(row["evidence_urls"], list) and row["evidence_urls"] and
                all(map(https, row["evidence_urls"])), f"{key}: missing primary evidence")
        require(row["commit_sha"] is None or (isinstance(row["commit_sha"], str) and
                re.fullmatch(r"[a-f0-9]{40}", row["commit_sha"])), f"{key}: invalid commit")
        require(row["review_status"] in STATUS and isinstance(row["responsible_stage"], str)
                and STAGE.fullmatch(row["responsible_stage"]), f"{key}: invalid disposition")
        for field in ("approved_fields", "rejected_fields", "restrictions"):
            require(isinstance(row[field], list) and all(isinstance(i, str) and i.strip() for i in row[field])
                    and len(set(row[field])) == len(row[field]), f"{key}: invalid {field}")
        require(not set(row["approved_fields"]) & set(row["rejected_fields"]), f"{key}: contradictory field rights")
        require(row["delivery_approval"] is None or https(row["delivery_approval"]),
                f"{key}: invalid distribution approval evidence")
        pin = row["artifact_sha256"]
        size = row["raw_size"]
        require((pin is None and size is None) or
                (isinstance(pin, str) and SHA256.fullmatch(pin) and type(size) is int and size > 0 and
                 row["artifact_url"] and row["version"] and row["retrieved_at"] and row["raw_format"]),
                f"{key}: incomplete artifact receipt")
        if row["review_status"] in APPROVED:
            require(pin and row["license_identifier"] and row["license_url"] and row["attribution"]
                    and row["approved_fields"] and row["commercial_use"] in {"yes", "conditional"}
                    and row["redistribution"] in {"yes", "conditional"}
                    and row["modification"] in {"yes", "conditional"}, f"{key}: incomplete distribution approval")
            if row["review_status"] == "APPROVED_WITH_CONDITIONS":
                require(row["restrictions"], f"{key}: missing license conditions")
        else:
            require(not row["approved_fields"] and row["delivery_approval"] is None,
                    f"{key}: unapproved source contains a grant")
        result[key] = row
    return result


def file_receipt(path):
    digest = hashlib.sha256()
    size = 0
    with Path(path).open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
            size += len(chunk)
    return size, digest.hexdigest()


def check_raw(path, source):
    key = source["source_id"]
    require(source["artifact_sha256"] is not None, f"{key}: source bytes are not pinned")
    with Path(path).open("rb") as handle:
        prefix = handle.read(512)
    check_signature(prefix, source["raw_format"], key)
    actual = file_receipt(path)
    require(actual == (source["raw_size"], source["artifact_sha256"]), f"{key}: size or SHA-256 mismatch")
    return actual


def check_signature(prefix, format_name, label):
    trimmed = prefix.lstrip(b" \t\r\n\xef\xbb\xbf")
    require(not trimmed.startswith(b"version https://git-lfs.github.com/spec/v1"), f"{label}: Git LFS pointer")
    require(not trimmed.startswith(b"<"), f"{label}: HTML or XML instead of catalog data")
    require(bool(prefix), f"{label}: empty payload")
    require((format_name == "csv+gzip") == prefix.startswith(b"\x1f\x8b"), f"{label}: invalid gzip signature")


def csv_rows(path, header, *, delimiter=",", compressed=False):
    opener = gzip.open if compressed else open
    with opener(path, "rb") as binary:
        with io.TextIOWrapper(binary, encoding="utf-8", errors="strict", newline="") as handle:
            reader = csv.DictReader(handle, delimiter=delimiter, strict=True)
            require(reader.fieldnames == header, "raw CSV field order or schema differs")
            for line, row in enumerate(reader, 2):
                require(None not in row and all(v is not None for v in row.values()),
                        f"CSV record {line}: missing or extra field")
                yield line, row


def number(value):
    if value in ("", None):
        return None
    require(not isinstance(value, bool) and isinstance(value, (str, int, float)), "expected a numeric measurement")
    result = float(value)
    require(math.isfinite(result), "non-finite measurement")
    return 0.0 if result == 0 else result


def ra_hours_to_degrees(value):
    hour = number(value)
    require(hour is not None and 0 <= hour < 24, "RA hours outside [0,24)")
    return hour * 15


def sexagesimal(value, *, ra=False):
    match = re.fullmatch(r"([+-]?)([0-9]{2}):([0-9]{2}):([0-9]{2}(?:\.[0-9]+)?)", value)
    require(match is not None, "invalid sexagesimal")
    sign, major, minutes, seconds = match.groups()
    major, minutes, seconds = int(major), int(minutes), float(seconds)
    require(minutes < 60 and seconds < 60, "invalid sexagesimal minutes or seconds")
    if ra:
        require(not sign, "signed RA hours")
        return ra_hours_to_degrees(major + minutes / 60 + seconds / 3600)
    require(sign and (major < 90 or (major == 90 and minutes == seconds == 0)), "Dec outside [-90,90]")
    return (-1 if sign == "-" else 1) * (major + minutes / 60 + seconds / 3600)


def hyg_distance(value):
    distance = number(value)
    require(distance is None or distance > 0, "invalid nonpositive stellar distance")
    return None if distance is None or distance >= 100_000 else distance


class Inventory:
    def __init__(self):
        self.nulls = Counter()
        self.ranges = {}
        self.errors = Counter()
        self.examples = defaultdict(list)

    def measure(self, field, value):
        if value is None:
            self.nulls[field] += 1
        else:
            low, high = self.ranges.get(field, (value, value))
            self.ranges[field] = min(value, low), max(value, high)

    def issue(self, reason, row_number, file_label):
        self.errors[reason] += 1
        if len(self.examples[reason]) < 5:
            self.examples[reason].append({"file": file_label, "record": row_number})

    def report(self):
        return {"nulls": dict(self.nulls), "ranges": self.ranges, "issues": dict(self.errors),
                "issue_examples": self.examples}


def audit_hyg(path):
    stat = Inventory()
    ids, n = Counter(), 0
    designations = {k: Counter() for k in ("hip", "hd", "hr", "gl", "bf", "proper")}
    sun = usable = eligible = sentinel = components = named = 0
    measurements = ("pmra", "pmdec", "rv", "mag", "absmag", "ci")
    coordinate_precision = motion_precision = 0.0
    coordinate_conflicts = motion_conflicts = 0
    empty_columns = Counter()
    for line, row in csv_rows(path, HYG_COLUMNS, compressed=True):
        n += 1
        empty_columns.update(key for key, value in row.items() if not value)
        key = row["id"]
        require(re.fullmatch(r"0|[1-9][0-9]*", key) is not None, f"HYG record {line}: invalid id")
        ids[key] += 1
        if key == "0":
            require(row["proper"] == "Sol", "unexpected HYG ID 0")
            sun += 1
            continue
        for field, counter in designations.items():
            if row[field]:
                counter[row[field]] += 1
        named += bool(row["proper"])
        components += bool(row["base"]) or row["comp"] not in {"", "1"} or row["comp_primary"] != key
        try:
            distance = number(row["dist"])
            sentinel += distance is not None and distance >= 100_000
            pc = hyg_distance(row["dist"])
        except ValueError:
            stat.issue("invalid_distance", line, "hyg")
            pc = None
        usable += pc is not None
        stat.measure("distance_pc", pc)
        try:
            ra = ra_hours_to_degrees(row["ra"])
            dec = number(row["dec"])
            require(dec is not None and -90 <= dec <= 90, "invalid Dec")
            ra_rad, dec_rad = number(row["rarad"]), number(row["decrad"])
            require(ra_rad is not None and dec_rad is not None, "missing radian coordinate")
            difference = abs((math.degrees(ra_rad) - ra + 180) % 360 - 180)
            disagreement = max(difference, abs(math.degrees(dec_rad) - dec))
            coordinate_precision = max(coordinate_precision, disagreement)
            if disagreement > 0.001:
                coordinate_conflicts += 1
                stat.issue("parallel_coordinate_disagreement", line, "hyg")
            stat.measure("ra_degrees", ra)
            stat.measure("dec_degrees", dec)
            eligible += 1
        except ValueError:
            stat.issue("missing_coordinate" if not row["ra"] or not row["dec"] else "invalid_coordinate", line, "hyg")
        for field in measurements:
            try:
                stat.measure(field, number(row[field]))
            except ValueError:
                stat.issue(f"invalid_{field}", line, "hyg")
        motion_conflict = False
        for native, radians_field in (("pmra", "pmrarad"), ("pmdec", "pmdecrad")):
            try:
                angle = number(row[radians_field])
                motion = number(row[native])
                if angle is None or motion is None:
                    continue
                disagreement = abs(math.degrees(angle) * 3_600_000 - motion)
                motion_precision = max(motion_precision, disagreement)
                motion_conflict |= disagreement > 1
            except ValueError:
                stat.issue(f"invalid_{radians_field}", line, "hyg")
        if motion_conflict:
            motion_conflicts += 1
            stat.issue("parallel_proper_motion_disagreement", line, "hyg")
    return {"rows": n, "solar_rows": sun, "non_solar_rows": n-sun, "coordinate_candidates": eligible,
            "raw_empty_fields": dict(empty_columns),
            "distance_sentinel": sentinel, "positive_usable_distance": usable,
            "component_indicators": components, "proper_names": named,
            "duplicate_primary_keys": sum(v > 1 for v in ids.values()),
            "identifier_collision_groups": {k: sum(v > 1 for v in c.values()) for k, c in designations.items()},
            "coordinate_representation_conflicts": coordinate_conflicts,
            "proper_motion_representation_conflicts": motion_conflicts,
            "max_decimal_vs_radian_axis_difference_degrees": coordinate_precision,
            "max_decimal_vs_radian_motion_difference_mas_year": motion_precision, **stat.report()}


def audit_openngc(paths):
    stat = Inventory()
    records, designations, messier = {}, Counter(), defaultdict(set)
    files = {}
    field_sources = defaultdict(Counter)
    for label, path in paths.items():
        info = {"rows": 0, "types": Counter(), "dso_coordinate_candidates": 0,
                "uncertain_other": 0, "designation_rows_without_coordinates": 0, "raw_empty_fields": Counter()}
        for line, row in csv_rows(path, OPEN_COLUMNS, delimiter=";"):
            name, kind = row["Name"], row["Type"]
            require(name.strip() != "", f"{label} record {line}: missing designation")
            info["rows"] += 1
            info["types"][kind] += 1
            info["raw_empty_fields"].update(key for key, value in row.items() if not value)
            designations[name] += 1
            records[name] = row
            if kind not in OPEN_TYPES:
                stat.issue("unknown_type", line, label)
            info["uncertain_other"] += kind == "Other"
            present = bool(row["RA"]) and bool(row["Dec"])
            info["designation_rows_without_coordinates"] += not present
            if present:
                try:
                    ra, dec = sexagesimal(row["RA"], ra=True), sexagesimal(row["Dec"])
                except ValueError:
                    stat.issue("invalid_coordinate", line, label)
                else:
                    stat.measure("ra_degrees", ra)
                    stat.measure("dec_degrees", dec)
                    info["dso_coordinate_candidates"] += kind in OPEN_DSO_TYPES
            elif row["RA"] or row["Dec"]:
                stat.issue("incomplete_coordinate", line, label)
            for field in ("MajAx", "MinAx", "B-Mag", "V-Mag", "J-Mag", "H-Mag", "K-Mag", "Pm-RA", "Pax"):
                try:
                    value = number(row[field])
                    if field in {"MajAx", "MinAx"} and value is not None:
                        require(value >= 0, "negative angular diameter")
                        value *= 60
                    stat.measure(field, value)
                except ValueError:
                    stat.issue(f"invalid_{field}", line, label)
            if row["M"]:
                require(re.fullmatch(r"[0-9]{1,3}", row["M"]) and 1 <= int(row["M"]) <= 110,
                        f"{label} record {line}: invalid Messier number")
                messier[int(row["M"])].add((label, name))
            for token in filter(None, row["Sources"].split("|")):
                field, separator, provider = token.partition(":")
                if not separator or not provider.isdecimal() or int(provider) not in {*range(1, 12), 99}:
                    stat.issue("unrecognized_field_source", line, label)
                else:
                    field_sources[field][provider] += 1
        files[label] = info
    target_groups, unresolved = 0, 0
    for row in records.values():
        if row["Type"] != "Dup":
            continue
        candidates = set()
        for field in ("NGC", "IC"):
            for number_text in row[field].split(","):
                if re.fullmatch(r"[0-9]{1,4}[A-Z]?", number_text.strip()):
                    digits = re.match(r"[0-9]+", number_text.strip()).group()
                    candidates.add(field + digits.zfill(4) + number_text.strip()[len(digits):])
        matched = {candidate for candidate in candidates if candidate in records and
                   records[candidate]["Type"] not in {"Dup", "NonEx"}}
        target_groups += bool(matched)
        unresolved += len(matched) != 1
    return {"files": files, "rows": sum(f["rows"] for f in files.values()),
            "duplicate_primary_keys": sum(v > 1 for v in designations.values()),
            "flagged_dup_with_any_candidate_target": target_groups, "flagged_dup_without_one_candidate": unresolved,
            "messier_ids": len(messier), "missing_messier": sorted(set(range(1, 111)) - set(messier)),
            "messier_multiple_claims": sorted(k for k, v in messier.items() if len(v) > 1),
            "m40": sorted(messier[40]), "m45": sorted(messier[45]), "producer_counts_by_field": dict(field_sources),
            **stat.report()}
