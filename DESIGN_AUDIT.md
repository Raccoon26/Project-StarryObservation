# DESIGN-01–06 audit

Audit baseline is GitHub main at `fc1cc2b`. Visual authority is DESIGN-01 for the navy/indigo/purple identity and constellation/mountain icon motif, UI_SPEC and DESIGN_TOKENS for native behavior and layout, DESIGN-05 for individual compositions, and DESIGN-06 Rev.1 for banner layout and eligibility. Historical notes and alternatives remain in place.

## File verification

`python3 scripts/audit_design.py` validates PNG signature, chunk CRC, compressed scanlines, manifest paths and dimensions, and shared token contracts. All 42 PNGs were also fully decoded by Pillow 11.3.0 and visually reviewed in local contact sheets. There is no separate DESIGN-01 NOTES file in the baseline. Its overview and the DESIGN-02 notes identify the style anchor. `00_HQ_REFRESH_NOTES.md` is historical package text and cannot establish delivered resolution.

| Files | Actual dimensions (pixels) | Finding |
|---|---:|---|
| DESIGN-01 `00_design_overview` | 1246 × 1262 | Style anchor |
| DESIGN-02 `00_design02_overview` and both alternatives, DESIGN-03 overview | 1536 × 1024 each | Generated boards, including superseded text |
| DESIGN-04 first overview | 1774 × 887 | Settings and accessibility board |
| DESIGN-04 second and alternate overview | 1536 × 1024 each | Supplement and alternative |
| DESIGN-06 overview | 1920 × 1180 | All four monetization references |
| Legacy `12_observation_plan_draft` | 231 × 515 | Historical crop with phone frame |
| DESIGN-05: 01, 02, 04–08, 09, 14, 15 | 863 × 1822 each | 10 standalone originals, no increase in native detail claimed |
| DESIGN-05: 03, 08a/b/c, 10–13, 16–24 | 1290 × 2796 each | 17 refreshed compositions, including planner 12 |
| DESIGN-06: 25 and 26 | 1290 × 2796 each | Purchase and restore states |
| DESIGN-06: 27 and 28 | 863 × 1966 and 863 × 1822 | Banner and ad-free home |
| `design/assets/app_icon.png` | 1024 × 1024 RGB | Draft motif recreation, production approval pending |

All 27 DESIGN-05 screen paths and sizes match the manifest. Earlier DESIGN-03/04 notes describe the original crops, including the old planner/icon. UI_SPEC now reflects the current files. The larger icon follows the mountain and constellation motif but changes the star arrangement and mountain silhouettes from the style anchor. It needs visual approval. No PNG was changed or bundled.

Pixel comparison of the decoded DESIGN-06 home variants found an insertion at zero-based row 1575, 144 pixels high. The 1575 rows above and 247 rows below match the ad-free home exactly. Recent records and tips remain fully visible in the reference. DEV-01 exercises the independent layout slot with local fixtures. SDK sizes, consent, fill and entitlement behavior still require production runtime verification in DEV-39.

## Visual findings and implementation rules

| References | Findings and required handling |
|---|---|
| DESIGN-01/02, home/sky/search/guidance | Old title includes internal version and several tabs say 星空. Normalize to ホーム / 星図 / 撮影 / 図鑑 / 記録, with Settings in Home's toolbar. Keep recommendations, dates, temperatures, positions, labels and weather grounded in calculated or verified sources. Direction reached means geometric alignment. |
| AR, results, encyclopedia, planner, records | Star fields, galaxy imagery, calendar events and observed examples are illustrative. Use a real camera feed with explicitly calculated overlays. Keep actual observations, detections, computed fields and records distinct. `上弦の後` in Home and historical inconsistent dates/labeling need reviewed production copy generated from actual science data. |
| DESIGN-03, camera 06–10, storage 16/17 | Some boards show a telescope icon, 48MP, silence, exact device temperature, background promises, or percentages without evidence. In the current individual views 08a correctly warns against screen lock and 08b labels limitations. Use actual per-mode device ranges, delivered dimensions, supported shutter control, foreground lifecycle, measured storage, and reliable recovery. Show elapsed time/exposure/frames for unlimited. |
| DESIGN-04, settings 14–15 and 18–24 | Preserve red preview intent while protecting original images. Use autonyms, system VoiceOver, contextual permissions, offline fallback, user-directed backups and solar warnings. Localize reviewed strings instead of copying generated text. Settings and permission screens must fit large text and compact viewports by scrolling. |
| DESIGN-06 25–28 | ¥500 is Japan's target. Use StoreKit localized price and verified restore status. Preserve cards and hit areas, suppress when space is insufficient, collapse all ad spacing when hidden. Bar in raster still says 星空. |

DESIGN-01 and many preserved originals have busier purple gradients and denser text than the flat DESIGN-05 screen refresh. Maintain the established identity and adapt native spacing to the viewport. Nominal sRGB token checks yielded standard-white on navy 18.93:1, standard button label 6.66:1, night body on night background 8.22:1 and night button label 6.63:1. Primary-on-card is 4.26:1 dark and 2.85:1 night, below 4.5:1 for normal text. Border-on-card is 2.10:1 and 1.84:1 respectively. DEV-01/37 must choose appropriate semantic roles and test nontext controls and actual rendered contrast before visual sign-off.

## Screenshot comparison protocol

For each implemented route, capture the actual iOS app at compact and large sizes, include Japanese and long translations, large Dynamic Type and RTL where applicable, and record simulator/device, OS, configuration, reference path, differences and a result artifact outside the source tree. Compare state, hierarchy, safe areas, image semantics, labels, accessible hit targets and contrast. Add VoiceOver, red mode, route-specific permission and lifecycle testing on hardware. Get review for material changes. The DEV-00 shell uses native tab presentation and a basic navy/purple background and buttons. Its sparse screen content and absent production icon are intentional stage differences. The 17e iOS 27.2 screenshots were visually checked against Home, Settings and Language. OS-native tab styling and a standard dark settings form differ from the illustrated custom controls. Japanese labels fit at default text size. In the AX XXXL Korean Home the product name wraps without truncation. Four AX XXXL locale settings screens move long headings to two lines where needed and preserve the selected language row and tab bar. See PROJECT_STATUS for artifact paths and later gates.

## DEV-01 implementation comparison

The approved dark navy and violet style is carried by the Home hero, grouped indigo cards, line icons and the five-item tab bar. The hero is a decorative landscape layered with live SwiftUI controls. Recommendations and recent records present honest empty or unavailable states, and the icon area remains reserved for an approved product icon. Settings uses native rows grouped in theme cards and exposes the currently implemented offline languages, display themes and glove preference. Full planner, camera, storage and notification screen designs keep their existing stage assignments.

The bottom banner follows DESIGN-06 Rev.1 as a layout sibling above the native tab controls with 8pt separation. Home content is shared by all fixture states. Accessibility layouts adapt in logical points, and the five-item rail scrolls horizontally at accessibility sizes. Full comparisons and test evidence are tracked in [DEV-01 verification](DEV-01_VERIFICATION.md).

Icon candidate `design/assets/app_icon.png` is a 1024 × 1024 RGB PNG without alpha or an embedded ICC profile. A full-scale preview shows a clean silhouette, continuous star lines, and the constellation-and-mountains motif. Reference framing is illustrative. The candidate has not been approved or submitted and remains outside the app bundle. Verify color management, asset-catalog treatment, alternate appearances and the final signed archive under H00-12.
