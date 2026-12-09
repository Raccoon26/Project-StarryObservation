# Native design system

The iPhone shell uses SwiftUI views in `App/DesignSystem`. Swift Core stays independent of SwiftUI and continues to supply the existing banner eligibility policy. This stage introduces reusable presentation and editable display preferences.

## Tokens and presentation

- `design/DESIGN_TOKENS.json` is the source for the three palettes, 28/22/18/16/14/12pt typography roles, spacing, radii, controls and animation duration. Run `python3 scripts/generate_design_tokens.py` after an approved change. Both CI hosts check generated Swift with `--check`; the app uses static values.
- `DesignTypography` scales system-role sizes with Dynamic Type, preserves native script fallback and applies tabular digits to metrics. Content is vertically scrollable. Accessibility text sizes use a horizontally scrollable five-tab strip and single-column Home shortcuts. The RTL fixture mirrors native layout direction. Selected controls expose the selected trait.
- Interactive buttons and rows use a 44pt minimum, or 56pt with the working glove preference. The primary minimum is 48pt and the shutter is 68pt at standard size. The Home/settings inset is 16pt. Selected tabs use the approved button fill and on-button ink. Reduced Motion disables the selection animation.
- Use semantic text roles on cards and elevated surfaces. Minimum audited text contrast is 4.86:1 in Standard Dark and 4.77:1 in Night Red. Power Saving uses the approved bright text on controls and its secondary gray against black (5.26:1 lowest tested pair). The secondary gray on the Power Saving control fill falls to 4.24:1, so it is reserved for decoration/outline there. Headings over the decorative asset use a dimming scrim. In-app themes change the interface and never process supplied observation images. Brightness control and active capture power management remain future stages.

## Components

| Group | SwiftUI components |
|---|---|
| Actions | Primary, secondary, destructive and chip variants of `DesignActionStyle`, plus `DesignIconButton` and shared `DesignIcon` |
| Structure | `DesignCard`, `DesignSectionHeader`, `DesignListRow`, `DesignSettingsRow`, `DesignDivider`, `DesignPageHeader`, `DesignTabBar` |
| Input | `DesignFilterChip`, `DesignSegmentedControl`, `DesignToggleRow`, `DesignNumericInput`, `DesignSlider`, `DesignSearchField` |
| States | `DesignStatusBadge`, `DesignStatePanel` variants for loading, empty, error, permission, offline, unavailable, warning and inline feedback, `DesignProgress`, system-backed confirmation |
| Observation | `ObservationCard` variants for objects, recommendations, records and equipment, `CoordinateDisplay`, `ObservationMetric`, `DesignCaptureControls`, `DesignShutterButton`, `CaptureStatusPanel`, `StorageUsageDisplay`, `ObservationImage` thumbnail and preview |

Pass localized strings and real values from the host. Empty or unavailable states are explicit. The indefinite progress state has no percentage. The gallery labels samples and does not access camera, storage, weather, catalog or network services.

## Home, settings and banner contract

Home includes the hero and settings link, recommendations shell, sky/capture/planner/library/records entry points, recent records and an observing tip. The planner opens an unavailable state until its implementation. Settings offers working language, theme and glove controls. Tab routing remains shell-level for DEV-02.

`DesignDockedPage` lays out a scroll viewport, optional banner slot and tab bar as vertical siblings within the safe area. The slot requires a measured finite size that fits the viewport while leaving usable scroll space, an active allowlisted route matching the policy route, and a positive result from Core's fail-closed policy. It reserves 8pt on both sides. A disallowed route, paid entitlement, no fill, inadequate space, settings, a protected Home modal, Night Red or Power Saving removes the slot entirely. DEV-39 supplies real SDK measurements and validates consent/runtime request behavior independently. DEV-01 uses Debug flags only: `--dev01-banner`, `--dev01-tall-banner`, `--dev01-oversized-banner`, `--dev01-ad-free`, and `--dev01-no-fill`. Without flags the app provides no banner fixture.

`--dev01-gallery` opens the Debug-only gallery. Optional arguments `--dev01-red`, `--dev01-power`, `--dev01-gloves`, `--dev01-long`, and `--dev01-rtl` preset fixture variants. Theme and glove controls are functional in regular Settings. Gallery controls remain excluded from Release.

## Asset provenance

`App/Assets.xcassets/DesignHorizon.imageset/horizon.jpg` is a decorative landscape generated with the built-in imagegen tool and encoded as a 1536 × 1024 JPEG of 219,336 bytes. It appears only as a Standard Dark decorative backdrop. It provides no mapped stars, observation results, or scientific imagery. Existing DESIGN references and the production icon candidate remain separate from the runtime asset catalog. The shared views use static fills and gradients, with animation on tab selection and active indeterminate progress. This stage adds no runtime UI dependency.

Imagegen prompt:

> Use case: stylized-concept. Asset type: decorative top-of-page backdrop texture for Starry Observation iPhone app, no user interface in the image. Wide landscape aspect ratio 3:2. Photorealistic wilderness twilight landscape at a very dark still lake, low alpine mountain ridgeline and silhouetted pine trees at the margins, navy-blue and indigo sky with tiny stars and a subtle violet cloudlike star haze. Deep blue shadows, restrained violet twilight at the horizon. Keep left and the entire top third especially deep navy with low contrast for overlaid white live typography. Mountain horizon low, lake beneath, natural and quiet with no people, no cards, no devices, no text, no logos, no watermark, no identifiable astronomical object or mapped constellation. This is a scenic decorative illustration and not a scientific photograph.

## DEV-02 route integration

The common dock now surrounds the active SwiftUI stack and keeps the DEV-01 sibling layout. The typed visible route determines whether the banner slot is eligible. Settings stays on the Home stack during language and display changes. The planner and tip use the central modal path. The same tab reselects the current screen; a labelled arrow and VoiceOver escape support returning. See [navigation architecture](NAVIGATION_ARCHITECTURE.md).
