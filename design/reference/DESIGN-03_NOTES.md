# DESIGN-03 — Camera and image processing references

Status: DRAFT / user approval pending. The overview is the original generated 1536 × 1024 PNG. The 11 named screen files are lossless crops from this same board, not independent high-resolution designs. Do not upscale and claim increased detail. Use them as composition references, not production assets or exact layout measurements. Preserve existing DESIGN-01 and DESIGN-02 references.

## Authoritative requirements over mockup text

- App name: 星空観測 / Starry Observation. Keep the DESIGN-01 approved app icon; do not substitute the telescope icon in this poster. The internal DESIGN-03 label is not part of the app name. Use the established five main tabs (ホーム, 星図, 撮影, 図鑑, 記録) and consistent settings navigation; hide tabs during active capture when appropriate.
- Japanese default; in-app language selection, accessible layouts, red night mode, large touch targets and clear textual warnings. Beginner UI first; professional controls are optional. No ads during navigation, capture or processing.
- Camera: show actual supported lens, capture format, resolution, RAW/ProRAW and shutter suppression availability per device and mode. No hidden downscaling, artificial upscaling or guaranteed silent shutter on unsupported devices. No repeated app-generated shutter effects, vibration or flash by default. Offer explicit supported alternatives with quality differences disclosed.
- Capture: selectable/custom duration or unlimited. Unlimited mode has elapsed time, cumulative exposure and frame count, not a fabricated completion percentage. Show pause/resume, extension, safe stop/save, and accidental-touch lock. Include test capture and timer. Keep a low-brightness foreground display; the poster's claims of continued background/locked-screen capture are NOT requirements and must not be presented as supported on ordinary iOS devices. Restore prior brightness and idle timer behavior after capture.
- Preflight: check free storage against a resolution/mode-specific workspace budget, battery, thermal state, stability and focus; mark estimates as such. All illustrative values are placeholders, not measured values. Never claim a guaranteed focus or cloud/weather assessment. Provide advice and distinguish blocking failures from warnings.
- Stacking: bounded frame queue, reusable buffers, tile processing when appropriate, high-precision accumulation without repeated lossy compression. App-private scratch space only, no intermediate Photos assets or Recently Deleted buildup. A/B verified checkpoints, safe recovery, no deletion of unsaved results during cache cleanup. Default export final result only; optional originals/video/candidates grow with time or count and require separate explicit storage limits and warnings. Avoid duplicate exports where possible.
- Capture result: plate solving identifies sky coordinates from detected stars; distinguish detected objects from catalog objects predicted to lie in the field. No fabricated identification or scientific evidence. Mark illustrations/stock imagery and aesthetic corrections; preserve scientific/unretouched output when available.
- Editor: non-destructive settings, reversible edits, before/after comparison; preserve native dimensions and disclose cropping or alignment edge loss. External stacking: import through supported pickers, check formats, handle orientation, and process in bounded batches without modifying originals. No invented RAW output from processed pixels.
- Observation log: actual dates, exposure, capture settings and observation status. Location export is opt-in; offline core. Storage manager: separate protected recovery, user results, removable caches and scratch space; confirmation for destructive operations; allow safe recovery/export before deletion.

## File map
- `06_camera.png`: 242 × 431 px crop; draft visual reference.
- `07_capture_check.png`: 244 × 431 px crop; draft visual reference.
- `08_long_exposure.png`: 243 × 431 px crop; draft visual reference.
- `08a_power_saving.png`: 240 × 431 px crop; draft visual reference.
- `08b_capture_settings.png`: 244 × 431 px crop; draft visual reference.
- `08c_pro_camera.png`: 245 × 431 px crop; draft visual reference.
- `09_capture_result.png`: 237 × 397 px crop; draft visual reference.
- `10_image_editor.png`: 240 × 397 px crop; draft visual reference.
- `13_observation_log.png`: 237 × 397 px crop; draft visual reference.
- `16_storage_management.png`: 241 × 397 px crop; draft visual reference.
- `17_image_stacking.png`: 238 × 397 px crop; draft visual reference.
