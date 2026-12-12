# DEV-07 verification

**Product integration PARTIAL.** The production Sky root renders geometric guidance and the ten real, offline-computed Solar System bodies at a known observation time and location. Star, constellation and deep-sky operating sources remain subject to DATA-01–08. DEV-07 branched from DEV-06 main `2c53096548fe8404cf1ee85b8a9e9e82a6337b5d`. DATA-01 is still PARTIAL in Draft PR #8. [Catalog contract](DATA_INTEGRATION_CONTRACT.md) · [Data audit PR](https://github.com/Raccoon26/Project-StarryObservation/pull/8)

## Software verification

- The original 90 Swift cases remain. Seven additional cases verify analytic gnomonic and stereographic results, seam wrapping, zenith/nadir, screen rotation, geographic poles, all ten DEV-05 ephemerides, culling against exhaustive results, LOD and label collisions, orientation quality fallback, rejected data and preference restoration.
- UI coverage includes the original 22 cases and added calculated/observer-absent chart, solar warning, persisted zoom, gloves and accessibility-size coverage. Candidate exact iOS 18.0 build 22A3351, latest simulator, unsigned Release and Linux/macOS CI reports are linked from the renderer PR.
- The acquisition source, SwiftUI import and catalog snapshot are offline. Release validation covers binary debug flags, absence of catalog/raw payloads and reference art, and minos 18.0 in the plist and binary.
- Architecture, comparison measurements and simulation limitations are in [renderer design](SKY_RENDERER_ARCHITECTURE.md), [projection](SKY_PROJECTION.md) and [benchmark](SKY_RENDERER_BENCHMARK.md). Physical sensors, GPU, thermal and battery acceptance remain unverified. No physical device search or installation was performed.

The first exact iOS 18.0 run verified the unsigned Release and passed 23 of 25 UI cases. The two failures were the manual azimuth adjustment and solar selection paths. The local iOS 27.2 baseline passed all 25 after its accessibility corrections. The floor follow-up keeps the original azimuth and state assertions, activates real accessible controls, constrains pan start points to the chart interior, and prints failure details when a hosted UI case fails. [First floor run](https://github.com/Raccoon26/Project-StarryObservation/actions/runs/48955463593)

## Design comparison

The chart keeps the approved navy/purple palette, direction marks, selected-object detail, five-tab structure and lower map controls. The background is generated vector geometry in all palettes. The night chart uses the existing low-light red palette. Native controls grow with Dynamic Type, retain glove targets and make the calculated body selection accessible. Search, guidance and AR retain their assigned later stages. The decorative galaxy, terrain and artificial star pattern in the reference are outside a scientific scene. Review the simulator capture evidence alongside DESIGN-05 02, 03, 05, 18 and 19. The protected-route context and preview fixtures are recorded with the validation run.

## Requirements

| Requirement | Audit |
|---|---|
| R01 | Native five-tab architecture, physical sky axes, adaptive controls, no bundled raster layout or reference image. |
| R02 | Offline geometric map, current/fixed time, manual/location fallback and projection. Search, AR and physical direction remain later. |
| R03 | Catalog provider contract. Approved operating data remains pending from DATA-01–08. |
| R04 | User DB v3, private storage, favorites and backup work remain under existing owners. |
| R05–R07 | Existing camera, workflow, image stack, checkpoints and Photos contracts preserved. |
| R08 | Geometry is explicitly calculated and never describes detection. Existing scientific pipeline and future solver rights preserved. |
| R09 | Japanese default and five installed locales retained. New map text passed mechanical validation. Native-language and scientific editorial reviews remain open. |
| R10 | The Sky root remains protected without an ad or purchase action. Existing banner and ownership policies preserved. |
| R11 | Minimum OS 18.0, release packaging and independent source guarantees checked through the assigned gates. |

All 62 roadmap stages, H00-01–12 and S06-01 remain in effect. DATA-02/03 have no new completion claim. DEV-08's data-independent search work depends on the DEV-07 software gate, and production search requires approved input sources.
