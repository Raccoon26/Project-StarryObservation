#!/usr/bin/env python3
"""Check pinned astronomy inputs without a network dependency."""
from pathlib import Path
import hashlib
import json
import re

root = Path(__file__).resolve().parents[1]
manifest = json.loads((root / "Vendor/AstronomyEngine/UPSTREAM.json").read_text())
assert manifest["version"] == "2.1.19" and re.fullmatch(r"[0-9a-f]{40}", manifest["commit"])
for row in manifest["files"]:
    assert hashlib.sha256((root / row["path"]).read_bytes()).hexdigest() == row["sha256"], row["path"]
directory = root / "Tests/Core/Fixtures/DEV05"
for line in (directory / "SHA256SUMS").read_text().splitlines():
    expected, filename = line.split("  ")
    assert filename in {"solar-system.json", "stellar.json"}
    assert hashlib.sha256((directory / filename).read_bytes()).hexdigest() == expected, filename
solar = json.loads((directory / "solar-system.json").read_text())
stellar = json.loads((directory / "stellar.json").read_text())
assert len(solar["sites"]) == 12 and sum(len(row["points"]) for row in solar["series"]) == 528
assert len(solar["events"]) == 60 and len(solar["phases"]) == 24 and len(solar["seasons"]) == 12
assert sum(len(row["points"]) for row in stellar["stars"]) == 288 and len(stellar["stars"]) == 8
for row in solar["series"] + solar["events"] + solar["phases"] + solar["seasons"] + [stellar]:
    assert re.fullmatch(r"[0-9a-f]{64}", row["source"]["rawSHA256"])
print("PASS: pinned astronomy engine, MIT notice and independent reference checksums")
