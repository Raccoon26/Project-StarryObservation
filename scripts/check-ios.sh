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
    ("C617.1" in reasons.get("NSPrivacyAccessedAPICategoryFileTimestamp", []),
     "missing reason for private checkpoint metadata"),
    (not any(path.name in reference_names for path in app.rglob("*.png")),
     "design reference copied into release bundle"),
    (all((app / f"{locale}.lproj/Localizable.strings").is_file()
         for locale in ("ja", "ko", "en", "zh-Hans", "zh-Hant")), "missing offline locale resource"),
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
                b"--dev02-routes", b"STARRY_NAVIGATION_TEST_KEY", b"Navigation test fixture"):
    if fixture in binary:
        raise SystemExit(f"Debug design fixture present in release binary: {fixture!r}")
tables = [plistlib_file for plistlib_file in sorted(app.glob("*.lproj/Localizable.strings"))]
keys = []
for table in tables:
    keys.append(set(plistlib.loads(subprocess.check_output(["plutil", "-convert", "xml1", "-o", "-", str(table)]))))
if not keys or any(table_keys != keys[0] for table_keys in keys[1:]):
    raise SystemExit("Inconsistent offline localization keys in release bundle.")
print("PASS: unsigned Release iOS 18.0 minimum, locale parity and Debug fixture exclusion")
PY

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
xcodebuild -project StarryObservation.xcodeproj -scheme StarryObservation \
    -destination "platform=iOS Simulator,id=$simulator" -derivedDataPath "$scratch/simulator" \
    -resultBundlePath "$scratch/ui.xcresult" -parallel-testing-enabled NO \
    CODE_SIGNING_ALLOWED=NO -quiet test
