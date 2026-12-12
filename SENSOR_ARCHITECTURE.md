# Sensor architecture

The iPhone adapter in `App/Sensors` owns one `CMMotionManager` and an explicitly requested `CLLocationManager` stream for the active Sky root. The SwiftUI direction card sends intents and renders the resulting state. Core contains quaternion math, device pose and coordinate transforms, frame selection, quality, filter, manual direction, calibration, solar geometry and generation checks. The Core package remains portable on iOS 16, macOS 13 and Linux.

## Platform APIs and frames

- `CMMotionManager` queries device motion, gyroscope, accelerometer, magnetometer and supported `CMAttitudeReferenceFrame` values. `CMDeviceMotion` supplies fused `CMAttitude.quaternion`, gravity, angular rate, user acceleration, calibrated magnetic field and a boot-relative timestamp. `CMRotationMatrix` is the equivalent SDK representation. The portable Core validates independently supplied matrix columns and transforms axes by quaternion.
- `CLLocationManager.headingAvailable()` establishes heading capability. `CLHeading` carries true and magnetic azimuth, age and horizontal heading accuracy. Its readings qualify native true north and inform quality. The adapter never adds the gap between the two headings to an existing pose.
- Select native `xTrueNorthZVertical` only with supported device motion, magnetometer and heading, a live user-authorized location stream, a recent location fix and a fresh valid OS true heading. A frame that fails to deliver fresh samples falls back. Otherwise select native `xMagneticNorthZVertical`, then `xArbitraryCorrectedZVertical`, then `xArbitraryZVertical` if each is reported. The last two remain relative. Manual location does not authorize or promote a hardware frame.
- The iOS SDK headers confirm that the motion manager, quaternion, frame and heading methods predate iOS 18. The only newer UI accessor, `effectiveGeometry`, has an iOS 26 availability guard and an iOS 18-compatible path.

[Apple Device Motion](https://developer.apple.com/documentation/coremotion/getting-processed-device-motion-data) · [True-north frame](https://developer.apple.com/documentation/coremotion/cmattitudereferenceframe/xtruenorthzvertical) · [CLHeading](https://developer.apple.com/documentation/corelocation/clheading)

## Lifecycle and backpressure

An active, uncovered Sky root may receive motion updates. Leaving the root, showing a presentation, changing to manual, becoming inactive, locking the screen, or entering the background stops live work. On return a fresh motion generation controls the requested frame. Frame changes also reset sampling and any prior alignment. Device Motion runs in pull mode and the adapter reads only its latest sample. Age, strictly increasing timestamps and generation checks discard stale or superseded work. Location updates deliver on the main run loop with identity checking against the current stream manager.

Requested rates are 30 Hz in ordinary use, 60 Hz while rotating quickly and 15 Hz in Power Saving. The model publishes direction at about 10 Hz plus quality changes. The bounded filter uses no per-sample dispatch backlog and does no I/O. The UI poll suspends between ticks. Astronomy runs separately when a manual observer is set and refreshes the demonstration Sun result every 30 seconds only on the active route. Future rendering owns frame scheduling and projection.

## Privacy and integration

Entry never prompts for location. The user can explicitly request foreground location access after reading the purpose. The stream stops when the user withdraws the request or leaves active sensor use. Core Location may return reduced accuracy. Manual latitude and longitude live in memory separately from the saved manual direction angles. The latest permitted device fix is kept only while the foreground stream is active, to qualify true heading and invalidate an alignment after a substantial location change. Neither device fixes nor motion samples are stored, logged or passed to advertising. Existing protection gates apply to the Sky root and its routes. The privacy manifest declares `35F9.1` for elapsed sample and session timing. There is no background location entitlement or request for Always authorization. [Apple required reasons](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitype)
