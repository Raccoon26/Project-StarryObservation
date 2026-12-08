# 星空観測 / Starry Observation

An offline-first stargazing and astrophotography app in development for iPhone. The initial release target is 1.0.0, with Japanese as the default language. Android is planned later. DEV-00 provides the native app shell, technical prototypes and audit evidence. See [current status](PROJECT_STATUS.md), [requirements](PROJECT_SPEC.md) and the [62-stage roadmap](DEVELOPMENT_ROADMAP.md).

## Run and test

Use Xcode 27.2 or a compatible Xcode with Swift 6 for the app. The provisional minimum is iOS 16. Open `StarryObservation.xcodeproj` and run the shared `StarryObservation` scheme with an iPhone simulator. Add a matching development provisioning profile before installing on a physical iPhone. The diagnostic camera route is available in Debug when the launch argument `--camera-probe` is present. Use `--camera-probe-report` to inspect rear lenses from the device console, and explicitly add `--camera-probe-test-photos` for one single shot per advertised format. See the [camera capabilities and field procedure](CAMERA_CAPABILITY_MATRIX.md).

```sh
sh scripts/check-foundation.sh
plutil -lint StarryObservation.xcodeproj/project.pbxproj App/PrivacyInfo.xcprivacy App/Localization/*.lproj/*.strings
xcodebuild -project StarryObservation.xcodeproj -scheme StarryObservation \
  -destination 'platform=iOS Simulator,name=iPhone 17e,OS=27.2' \
  -derivedDataPath /tmp/starry-xcode -parallel-testing-enabled NO \
  CODE_SIGNING_ALLOWED=NO test
xcodebuild -project StarryObservation.xcodeproj -scheme StarryObservation \
  -configuration Release -destination 'generic/platform=iOS' \
  -derivedDataPath /tmp/starry-iphoneos CODE_SIGNING_ALLOWED=NO build
swift run -c release --scratch-path /tmp/starry-swift SyntheticStack 4032 3024 12
```

App resources are confined to `App/`. The testable Swift package is under `Core/`, and `design/` contains reference material. GitHub Actions runs portable validation on a standard Ubuntu runner for this public repository. The standard macOS job runs Swift and iOS simulator regressions plus the unsigned release-bundle check. CI uploads no build or simulator artifacts. Physical camera evidence is recorded separately. Local Xcode results and screenshots remain outside the source tree. Review the [design audit](DESIGN_AUDIT.md), [feasibility](TECHNICAL_FEASIBILITY.md) and [dependency licenses](DEPENDENCY_LICENSES.md) before later imports or integration.
