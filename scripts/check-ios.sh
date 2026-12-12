#!/bin/sh
set -eu
cd "$(dirname "$0")/.."

if [ -n "${STARRY_IOS_EVIDENCE:-}" ]; then
    scratch="$STARRY_IOS_EVIDENCE"
    mkdir -p "$scratch"
else
    scratch="$(mktemp -d "${TMPDIR:-/tmp}/starry-ios.XXXXXX")"
    trap 'rm -rf "$scratch"' EXIT
fi

python3 scripts/audit_localization.py
xcodebuild -version
plutil -lint StarryObservation.xcodeproj/project.pbxproj App/PrivacyInfo.xcprivacy App/Localization/*.lproj/*.strings
xcodebuild -project StarryObservation.xcodeproj -scheme StarryObservation \
    -configuration Release -destination 'generic/platform=iOS' -derivedDataPath "$scratch/device" \
    CODE_SIGNING_ALLOWED=NO -quiet build

app="$scratch/device/Build/Products/Release-iphoneos/StarryObservation.app"
python3 - "$app" <<'PY'
from pathlib import Path
import plistlib
import re
import subprocess
import sys

app = Path(sys.argv[1])
info = plistlib.loads((app / "Info.plist").read_bytes())
privacy = plistlib.loads((app / "PrivacyInfo.xcprivacy").read_bytes())
reasons = {item["NSPrivacyAccessedAPIType"]: item["NSPrivacyAccessedAPITypeReasons"]
           for item in privacy["NSPrivacyAccessedAPITypes"]}
reference_names = {path.name for path in Path("design").rglob("*.png")}
checks = (
    (info.get("CFBundleShortVersionString") == "1.0.0", "unexpected release version"),
    (info.get("MinimumOSVersion") == "18.0", "unexpected app minimum iOS version"),
    (info.get("NSCameraUsageDescription") != "カメラが対応する撮影設定と出力サイズを確認します。",
     "diagnostic camera permission text present in release"),
    (privacy.get("NSPrivacyTracking") is False, "unexpected privacy tracking declaration"),
    (privacy.get("NSPrivacyCollectedDataTypes") == [], "unexpected off-device data collection declaration"),
    (info.get("NSLocationWhenInUseUsageDescription") and info.get("NSMotionUsageDescription"),
     "missing contextual motion or location purpose string"),
    (not info.get("NSLocationAlwaysAndWhenInUseUsageDescription")
     and not info.get("NSLocationAlwaysUsageDescription")
     and "location" not in info.get("UIBackgroundModes", []), "unexpected always/background location"),
    ("35F9.1" in reasons.get("NSPrivacyAccessedAPICategorySystemBootTime", []),
     "missing reason for sensor sample age measurement"),
    ("C617.1" in reasons.get("NSPrivacyAccessedAPICategoryFileTimestamp", []),
     "missing reason for private checkpoint metadata"),
    ("E174.1" in reasons.get("NSPrivacyAccessedAPICategoryDiskSpace", []),
     "missing reason for on-device write capacity check"),
    (not any(path.name in reference_names for path in app.rglob("*.png")),
     "design reference copied into release bundle"),
)
for valid, reason in checks:
    if not valid:
        raise SystemExit(reason)
executable = app / info["CFBundleExecutable"]
build = subprocess.check_output(["xcrun", "vtool", "-show-build", str(executable)], text=True)
if set(re.findall(r"^\s*minos\s+(\S+)$", build, re.M)) != {"18.0"}:
    raise SystemExit(f"Unexpected Release Mach-O minimum OS:\n{build}")
binary = executable.read_bytes()
for fixture in (b"--dev01-gallery", b"--dev01-banner", b"Banner layout fixture", b"Object fixture",
                b"--dev02-routes", b"STARRY_NAVIGATION_TEST_KEY", b"Navigation test fixture",
                b"--dev03-language-preview", "Alle verfügbaren Anzeigesprachen durchsuchen".encode(),
                b"--dev04-storage-smoke", b"DEV04-Fixture-", b"DEV04 synthetic observation",
                b"--dev05-astronomy-diagnostic", b"DEV05 astronomy PASS",
                b"--dev06-sensor-diagnostic", b"DEV06 sensor diagnostic",
                b"--dev07-sky-preview", b"--dev07-synthetic-sky", b"DEV07 preview", b"DEV07 synthetic sky",
                b"--dev07-sky-performance", b"STARRY_SEARCH_TEST_KEY", b"--dev08-favorite-error", b"--dev08-rtl", b"DEV08-Fixture-"):
    if fixture in binary:
        raise SystemExit(f"Debug design fixture present in release binary: {fixture!r}")
if any(path.suffix.lower() in {".sqlite", ".sqlite3", ".db", ".stack", ".csv", ".gz", ".fits"} for path in app.rglob("*")):
    raise SystemExit("Unexpected test/catalog database or checkpoint in Release")
if any(path.name in {"solar-system.json", "stellar.json"} for path in app.rglob("*.json")):
    raise SystemExit("Unexpected astronomy reference fixture in Release")
notice = next(iter(app.rglob("AstronomyEngine-LICENSE.txt")), None)
if notice is None or notice.read_bytes() != Path("Core/Notices/AstronomyEngine-LICENSE.txt").read_bytes():
    raise SystemExit("Missing astronomy engine license in Release")
print("PASS: unsigned Release iOS 18.0 minimum and Debug fixture exclusion")
PY
python3 scripts/audit_localization.py --bundle "$app"

xcrun simctl list --json > "$scratch/simulators.json"
simulator="$(python3 - "$scratch/simulators.json" "${STARRY_SIMULATOR_ID:-}" "${STARRY_IOS_RUNTIME_VERSION:-}" <<'PY'
import json
from pathlib import Path
import sys

data = json.loads(Path(sys.argv[1]).read_text())
requested_device, requested_version = sys.argv[2:]
def runtime_priority(runtime):
    version = runtime["version"]
    standard = runtime["identifier"].endswith(".iOS-" + version.replace(".", "-"))
    return tuple(map(int, version.split("."))), standard

runtimes = [runtime for runtime in data["runtimes"]
            if runtime.get("isAvailable") and ".SimRuntime.iOS-" in runtime["identifier"]
            and runtime_priority(runtime)[0] >= (18, 0)]
for runtime in sorted(runtimes, key=runtime_priority, reverse=True):
    if requested_version and runtime["version"] != requested_version:
        continue
    candidates = [device for device in data["devices"].get(runtime["identifier"], [])
                  if device.get("isAvailable") and (
                      device["udid"] == requested_device if requested_device
                      else ".SimDeviceType.iPhone-" in device.get("deviceTypeIdentifier", "")
                  )]
    if candidates:
        selected = next((device for device in candidates if device["name"].endswith("e")), candidates[0])
        print(f'Simulator: {selected["name"]}, iOS {runtime["version"]} ({runtime["buildversion"]})', file=sys.stderr)
        print(selected["udid"])
        break
else:
    raise SystemExit(f'No available matching iPhone simulator (requested runtime: {requested_version or "any"}).')
PY
)"
test_status=0
xcodebuild -project StarryObservation.xcodeproj -scheme StarryObservation \
    -destination "platform=iOS Simulator,id=$simulator" -derivedDataPath "$scratch/simulator" \
    -resultBundlePath "$scratch/ui.xcresult" -parallel-testing-enabled NO \
    CODE_SIGNING_ALLOWED=NO -quiet test || test_status=$?
if [ -f "$scratch/ui.xcresult/Info.plist" ]; then
    xcrun xcresulttool get test-results summary --path "$scratch/ui.xcresult" || true
    if [ "$test_status" -ne 0 ] &&
        xcrun xcresulttool get test-results tests --path "$scratch/ui.xcresult" > "$scratch/test-tree.json"; then
        python3 - "$scratch/test-tree.json" <<'DETAILS'
import json
import sys

def failures(nodes, test=""):
    for node in nodes:
        name = node.get("name", "")
        kind = node.get("nodeType")
        current = name if kind == "Test Case" else test
        if kind == "Failure Message" and current:
            line = node.get("sourceLocation", {}).get("lineNumber")
            print(f"UI test {current} at line {line}: {name}")
        failures(node.get("children", []), current)

with open(sys.argv[1], encoding="utf-8") as tree:
    failures(json.load(tree).get("testNodes", []))
DETAILS
    fi
    if xcrun xcresulttool export attachments --test-id 'ShellTests/testDEV05AstronomyRunsOfflineInDebugDiagnostic()' \
        --path "$scratch/ui.xcresult" --output-path "$scratch/astronomy-evidence" >/dev/null 2>&1; then
        python3 - "$scratch/astronomy-evidence" <<'ASTRO'
from pathlib import Path
import re
import sys

for f in Path(sys.argv[1]).glob("*"):
    if f.is_file() and f.stat().st_size <= 256:
        value = f.read_bytes().strip()
        if re.fullmatch(rb"DEV05 astronomy PASS bodies=10 streamed=665000 ms=[0-9]+ peakRSS=[0-9]+", value):
            print(value.decode())
ASTRO
    fi
    if xcrun xcresulttool export attachments --test-id 'ShellTests/testDEV04PrivateStoragePersistsAndReopens()' \
        --path "$scratch/ui.xcresult" --output-path "$scratch/storage-evidence" >/dev/null 2>&1; then
        python3 - "$scratch/storage-evidence" <<'PY'
from pathlib import Path
import re
import sys

for f in Path(sys.argv[1]).glob("*"):
    if f.is_file() and f.stat().st_size <= 256:
        value = f.read_bytes().strip()
        if re.fullmatch(rb"DEV04 storage (seed|read) PASS sqlite=[0-9.]+ fts5=(true|false)", value):
            print(value.decode())
PY
    fi
fi
exit "$test_status"
