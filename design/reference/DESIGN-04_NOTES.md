# DESIGN-04 — settings and final design package

Status: proposed references, user approval pending. Do not mark all UI or production assets complete based on the generated poster's 100% label.

## Package
- `00_design04_overview.png`: original 1774 × 887 board, settings/language/night/accessibility/onboarding.
- `00_design04_overview_02.png`: original 1536 × 1024 board, permissions/errors/equipment/backup/calendar and supplementary ideas.
- `00_design04_overview_alt.png`: original 1536 × 1024 alternative overview; not an authoritative spec.
- `14_settings.png`, `15_language.png`, `18_night_mode.png`, `19_accessibility.png`, `20_onboarding.png`: native-resolution crops from the first board, approximately 340 × 720 px.
- `21_permissions.png`, `22_error_states.png`, `23_equipment.png`, `24_backup_restore.png`, `12_observation_plan.png`: native-resolution crops from the second board, approximately 210 × 370–392 px. Planner is a revised composition, not an independent high-resolution reference. Existing `12_observation_plan_draft.png` may remain as historical reference; prefer the new composition.
- `../assets/app_icon.png`: 108 × 109 px crop of the original DESIGN-01 constellation/mountain icon; reference only. Not an App Store-ready icon. Reproduce at production size with original vector/high-resolution art and verify fidelity. Do not use telescope icon from DESIGN-03/04 boards.
- `../DESIGN_TOKENS.json` and `../UI_SPEC.md`: shared implementation baseline resolving conflicts in generated images; design tokens are logical points, not screenshot measurements.

## Mandatory corrections to generated images
1. App name 星空観測 / Starry Observation, no v4.0 or DESIGN tag in app. No new telescope icon. Five main tabs ホーム / 星図 / 撮影 / 図鑑 / 記録. Settings via toolbar; planner within home/sky. Onboarding and immersive capture can omit tabs.
2. No account/sign-in. Do not require all permissions up front or show fake OS permission prompts. Contextual optional permissions; manual location and offline map still usable. Photos access minimized; app-private staging and final export only.
3. No cloud service assumption from cloud icons. Backup is user-directed file export/import; optional system destination, no mandatory iCloud. Preserve private data by choice, no implicit uploads.
4. Languages shown by names/autonyms (no misleading flag mapping). Japanese default; 33+ is a target, not achieved localization. UI, astronomical terms, search and accessibility must be verified. VoiceOver follows OS, not a fictitious app switch.
5. Red mode applies to actual active interface and preview only, no forced bright flashes; maintain accessible status symbols and text. Do not alter saved image for display-only tint. No background/locked-screen capture promise, no fabricated progress in unlimited mode.
6. All dates, scientific values, recommendation scores, camera modes and device limits in illustrations are placeholders. Telescope FOV must derive from valid equipment data with assumptions and safe solar warnings. Distinguish predicted positions and actual detections.
7. Maintain all previous camera/storage/quality/privacy requirements; no hidden downscaling, no mandatory server, no repeated effects, silent only where supported, no intermediate Photos/Recently Deleted assets, protected checkpoints and bounded working data.
8. No fabricated or unlicensed astronomical images as final catalog content. Generated boards are design references only. Production UI must be drawn natively and localized, not implemented as a screenshot.

## Upload
Merge the `design/` directory into the existing repository root; preserve DESIGN-01–03 and their notes. No files in this archive delete or replace those existing references. DESIGN-04 is ready for review, not proof that coding, high-resolution production art, complete localization, or device testing has finished.
