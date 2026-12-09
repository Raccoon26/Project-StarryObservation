# Camera capability and field verification

The DEV-00 diagnostic covers AVFoundation enumeration and individual test captures. The iPhone 13 Pro Max rows below come from instrumented device captures. iPhone generations, alternative formats/modes, manual settings, sustained cadence and regional behavior require more hardware coverage.

| Constraint | Supported query or evidence | DEV-00 result |
|---|---|---|
| Model/lens | Discover rear and front physical wide, ultra-wide and telephoto devices with `AVCaptureDevice.DiscoverySession`. Record camera type, OS and model. Use device IDs only for session selection. | Paired iPhone 13 Pro Max iOS 27.3 (24C65) was provisioned using the existing development identity after approval. All three rear physical lenses were enumerated. Apple lists a 12MP rear camera system and ProRAW. [Apple 13 Pro Max specs](https://support.apple.com/en-euro/111870) |
| Active format/photo maximum | Settle an iOS 16+ photo session for one camera, query `activeFormat.supportedMaxPhotoDimensions`; choose largest by pixel area, set output and request ceiling. Validate reported ceiling again before capture. | All three rear active `.photo` configurations advertised 4032 × 3024 and delivered that size in the tested combinations. The ceiling remains a request. Full format negotiation and 24/48MP devices are DEV-15/16 and QA-03. [Output ceiling](https://developer.apple.com/documentation/avfoundation/avcapturephotooutput/maxphotodimensions), [Apple high-resolution capture](https://developer.apple.com/videos/play/wwdc2026/304/) |
| Processed, Bayer RAW, ProRAW | Enumerate current output formats and query ProRAW after installing the input and output. Recheck support at request time. Keep exposure/quality, lens switches, binning, sensor mode, and computational/deferred-delivery policy in the combination key. | Single processed, Bayer RAW and ProRAW requests succeeded on each rear lens in the active configuration. Cadence, other modes and other models are NOT_TESTED. [Apple RAW/ProRAW](https://developer.apple.com/documentation/avfoundation/capturing-photos-in-raw-and-apple-proraw-formats) |
| Delivered size | Record requested pixel dimensions, resolved processed or RAW dimensions as applicable, orientation and final encoded width/height (RAW container may contain thumbnails). Treat deferred proxies as provisional and report deltas. | AVFoundation resolved processed or RAW size and ImageIO primary-image size both matched every request on the tested device. The diagnostic discards encoded data after extracting dimensions. No file or Photos persistence. |
| ISO and exposure | Query active-format ISO and exposure range, validate custom exposure support and delivered EXIF; inspect throughput across exposure settings and quality priorities. | The queried active-format ranges are recorded below. Actual custom exposures, focus/WB, cadence, deferred delivery and repeated-shot limits are NOT_TESTED. |
| Official silent still | iOS 18+ only: `isShutterSoundSuppressionSupported` then set `isShutterSoundSuppressionEnabled` per request. SDK explicitly returns false in jurisdictions where sound cannot be disabled and rejects suppression requests when unsupported. | The connected device configuration reported unsupported on all rear lenses. All nine shots left suppression disabled. Acoustic output and other geographic/storefront scenarios are NOT_TESTED. The approved iOS 18.0 app floor gives API availability. Each request still depends on the device and runtime capability. No app audio, haptic or automatic flash generation. [Apple shutter support](https://developer.apple.com/documentation/avfoundation/avcapturephotooutput/isshuttersoundsuppressionsupported), AVFoundation 27.2 SDK headers |
| Video alternative | Consider intentional video-frame mode with legal/platform behavior verified, exposure and pixel format measured, and actual frame dimensions/bit depth/processing shared with user before selection. Example 3840 × 2160 is 8.29MP. | Design only. No promise of silence or equal RAW/native still quality. No sound or resolution workaround. |
| Interruptions | Observe capture interruptions and runtime errors, background/inactive transitions, pressure and media service resets. Stop scheduling early and retain recovery; revalidate config before explicit resume. | Diagnostic stops on background and view exit and rejects requests if interrupted. App's long capture state machine, protected idle timer, foreground dimming and interruption recovery remain DEV-20/24/25/38. [Apple interruption types](https://developer.apple.com/documentation/avfoundation/avcapturesession/interruptionreason/videodevicenotavailableinbackground) |

## Physical capture evidence — 2026-12-08 JST

iPhone 13 Pro Max, iOS 27.3 (24C65), Debug build signed with its existing Apple Development identity and a matching development profile. At the start of the test, thermal state was nominal and Low Power Mode was off. The diagnostic connected each physical rear lens to a separate `.photo` session.

| Rear lens | Reported photo ceiling | Queried exposure range | Queried ISO range | Requested, resolved and encoded size for each format |
|---|---:|---:|---:|---|
| Wide | 4032 × 3024 | 0.000015–1.0 s | 34–7616 | Processed, Bayer RAW, ProRAW each 4032 × 3024 |
| Ultra-wide | 4032 × 3024 | 0.000015–1.0 s | 24–2304 | Processed, Bayer RAW, ProRAW each 4032 × 3024 |
| Telephoto | 4032 × 3024 | 0.000015–1.0 s | 21–2688 | Processed, Bayer RAW, ProRAW each 4032 × 3024 |

Nine shots succeeded. A post-capture listing of the app data container found no image or video file paths. The probe does not call the Photos library. All three rear lens configurations reported official suppression unavailable. The reported active video format dimensions were 4032 × 3024 on this capture configuration. Actual continuous-frame output was not measured. Manual exposure, sustained capture, interruptions, low disk, front camera, alternate geographic conditions, acoustic verification, and high-resolution models remain open.

## Device procedure

The Debug-only `--camera-probe-report` argument opens a foreground rear-lens inventory and writes capability facts to the device console. Adding `--camera-probe-test-photos` explicitly requests one photo per advertised format on each rear lens when the app is active and camera access is granted. The Flash setting is off, and the system shutter may be audible. Use a controlled nonpersonal scene. For manual use, use the Debug scheme with `--camera-probe`; open 撮影 → Camera capability probe and select one lens. Inspect the active configuration, then request explicit individual images while varying processed/Bayer/ProRAW and shutter suppression wherever the device reports the option. Use a controlled, consented environment. Record model, OS build, lens, format, video format dimensions, requested and actual still dimensions, exposure, ISO, flash status, shutter support and acoustic observation, and error/interruptions. Strip device IDs, exact location and personal images from published logs. For H00-11, DEV-15 and QA-05 use compatible physical hardware on iOS 18.0 to verify the approved floor. Exercise different lens/format combinations on a representative modern 48MP-capable iPhone in the assigned camera stages. An iPhone 13 Pro Max does not establish 24/48MP operation. Verify regional cases on legitimately available devices/environments and honor the current runtime result. Test camera denial, interruptions, low light, settings changes, battery/thermal/low storage, system lock, reentry and app restart. QA-03/04 owns complete camera coverage.

Example commands using an already configured development team and connected iPhone:

```sh
xcodebuild -project StarryObservation.xcodeproj -scheme StarryObservation \
  -configuration Debug -destination "id=$STARRY_TEST_DEVICE" \
  -derivedDataPath /tmp/starry-iphoneos \
  DEVELOPMENT_TEAM="$STARRY_DEVELOPMENT_TEAM" CODE_SIGN_STYLE=Automatic build
xcrun devicectl device install app --device "$STARRY_TEST_DEVICE" \
  /tmp/starry-iphoneos/Build/Products/Debug-iphoneos/StarryObservation.app
xcrun devicectl device process launch --device "$STARRY_TEST_DEVICE" --terminate-existing \
  --console com.raccoon26.StarryObservation -- --camera-probe-report
```

## DEV-00R device replay

Using the existing profile, the hardened foreground diagnostic repeated all nine rear-lens still captures on the same iPhone 13 Pro Max / iOS 27.3. Every combination matched at 4032 × 3024 in requested, resolved and encoded dimensions. Public suppression was unavailable on all three lens configurations. The original detailed evidence above remains valid. Actual acoustics and broader capability remain [H00-01/H00-02](REQUIREMENTS_MATRIX.md#dev-00r-follow-on-gates).
