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
import sys

app = Path(sys.argv[1])
info = plistlib.loads((app / "Info.plist").read_bytes())
privacy = plistlib.loads((app / "PrivacyInfo.xcprivacy").read_bytes())
reasons = {item["NSPrivacyAccessedAPIType"]: item["NSPrivacyAccessedAPITypeReasons"]
           for item in privacy["NSPrivacyAccessedAPITypes"]}
reference_names = {path.name for path in Path("design").rglob("*.png")}
checks = (
    (info.get("CFBundleShortVersionString") == "1.0.0", "unexpected release version"),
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
binary = (app / info["CFBundleExecutable"]).read_bytes()
for fixture in (b"--dev01-gallery", b"--dev01-banner", b"Banner layout fixture", b"Object fixture",
                b"--dev02-routes", b"STARRY_NAVIGATION_TEST_KEY", b"Navigation test fixture"):
    if fixture in binary:
        raise SystemExit(f"Debug design fixture present in release binary: {fixture!r}")
tables = [plistlib_file for plistlib_file in sorted(app.glob("*.lproj/Localizable.strings"))]
keys = []
for table in tables:
    import subprocess
    keys.append(set(plistlib.loads(subprocess.check_output(["plutil", "-convert", "xml1", "-o", "-", str(table)]))))
if not keys or any(table_keys != keys[0] for table_keys in keys[1:]):
    raise SystemExit("Inconsistent offline localization keys in release bundle.")
print("PASS: unsigned release design bundle, locale parity and Debug fixture exclusion")
PY

simulator="${STARRY_SIMULATOR_ID:-}"
if [ -z "$simulator" ]; then
    xcrun simctl list devices available --json > "$scratch/devices.json"
    simulator="$(python3 - "$scratch/devices.json" <<'PY'
import json
import re
from pathlib import Path
import sys

runtimes = json.loads(Path(sys.argv[1]).read_text())["devices"]
ios = {tuple(map(int, match.group(1).split("-"))): value for key, value in runtimes.items()
       if (match := re.fullmatch(r"com\.apple\.CoreSimulator\.SimRuntime\.iOS-(\d+(?:-\d+)*)", key))}
for version in sorted(ios, reverse=True):
    candidates = [device for device in ios[version]
                  if device.get("isAvailable") and device["name"].startswith("iPhone")]
    if candidates:
        print(next((device for device in candidates if device["name"].endswith("e")), candidates[0])["udid"])
        break
else:
    raise SystemExit("No available iPhone simulator runtime.")
PY
)"
fi
xcodebuild -project StarryObservation.xcodeproj -scheme StarryObservation \
    -destination "platform=iOS Simulator,id=$simulator" -derivedDataPath "$scratch/simulator" \
    -resultBundlePath "$scratch/ui.xcresult" -parallel-testing-enabled NO \
    CODE_SIGNING_ALLOWED=NO -quiet test
