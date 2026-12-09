# Navigation architecture

DEV-02 keeps five independently indexed paths in `StarryCore`. The app's `NavigationCoordinator` submits an intent on the main actor. The reducer validates the destination, selected tab, modal and work state before changing anything. The SwiftUI view binds a `NavigationStack` to the selected tab's path and gives that stack the tab's identity. Hidden tabs keep their path and lightweight screen state while their view trees remain unmounted. The dock is outside the stack. Reselecting the active tab leaves its current screen intact. Back and an explicit pop-to-root go through the same reducer. A stale system pop can only match the active tab and a valid prefix of its current path.

## Routes and feature ownership

| Owner | Defined destinations |
|---|---|
| Home | Root, recommendations, planner, observing tips, recent records, settings |
| Sky | Root, search, object, guidance, AR, time, location, equipment field of view |
| Capture | Root, camera controls, preflight, capture settings, pro camera, long capture, power-saving capture, result, result editor, external stacking |
| Catalog | Root, categories, search, object, related objects, favorites, equipment guidance |
| Records | Root, record detail, statistics, calendar, recoverable work, editor, full-screen preview |
| Settings, under Home | Language, theme/display, accessibility, capture, observations and alerts, equipment, storage, backup/restore, ad removal, purchase restore, privacy, help, app information |
| Presentations | One sheet or full-screen cover. Planner, tip and contextual permission routes use sheets. Camera controls, onboarding, image preview and safety can use full screen. AR and immersive capture routes can hide the dock. |

Production connects the five roots, the Settings screen and Home shortcuts, planner availability and tips. Settings language/display controls continue to work in place. Reserved destinations are blocked in production until the owning stage implements them. Debug route previews verify path behavior with labeled fixtures and may be launched with `--dev02-routes`. The camera diagnostic launch and its public capability checks continue to run independently of a product capture session.

`ObservationRoute` validates its `RouteReference` at construction. Object, record, result, plan and checkpoint references use bounded opaque IDs. A translated name, path, image, camera object or session reference has no slot in this model. A cross-tab open targets a route's owner while preserving the other four paths. It reuses an existing identical destination in the target path. Typical links are recommendation → catalog object, catalog object → sky or guidance, sky target → capture settings/preflight, result → record, record → editor, planner → search, and Settings → storage.

Onboarding is a future full-screen destination with an explicit dismissal. Help can offer reopening. Permission routes are reserved for the requesting feature and permission denial can return to its safe entry or alternative. For example, camera or location denial can return to manual sky, photo denial can leave a result in private storage, and notification denial can leave a plan without a reminder. App startup and restoration submit no permission request.

## Runtime and stored state

The screen key is tab plus typed route. Runtime state can carry a stable selected object, query, filters, sort, date, semantic scroll ID, expanded state, text draft and map options. A tab change retains this state. A committed pop releases that screen's state. Feature owners register protected work whenever leaving could lose data. Decoded paths have a maximum of 16 entries per tab. Text and option counts are bounded in memory, and payload types exclude images and work buffers.

The single-window iPhone shell uses an app-private UserDefaults key, `starry.navigation`. Version 1 persists the selected tab, the allowlisted Settings path and known Home/Settings scroll section IDs. Language, display mode and glove mode continue in their existing preference keys. Scroll restoring uses stable content IDs with `ScrollViewReader`; it can land on the nearest reachable section after accessibility size or language changes. Keep per-route scroll observations in memory, debounce the eligible checkpoint write, and flush on navigation or backgrounding when its encoded value changes.

Read at most 16 KiB. A corrupt or unrecognized schema returns to Home with empty paths. An invalid tab falls back to Home. An unknown, mismatched, unavailable or repeated entry truncates only its path at the first invalid entry. Unknown scroll IDs are discarded. Restoration always applies the production allowlist, including when a Debug gallery runs. Free-form text, fixture destinations, pending modals and their confirmations, protected work, automatic permissions or purchases, and live sessions are outside the checkpoint. The preference key has no access to recordings, image files, checkpoint folders or databases. DEV-24 and DEV-35 own recovery of actual work.

## Protection and advertising

| Operation state | Navigation behavior |
|---|---|
| Idle | Apply a valid intent immediately. |
| Active capture, composition, backup, restoration or export | Defer the move and show a working notice. |
| Capture preparation, paused capture, an unsaved result or editing | Ask once. Cancel leaves the screen and data intact. Confirmation supplies a work ID and a unique exit-request ID to the feature owner. Only successful acknowledgement of the current request applies the saved intent. |
| Modal open or previous modal dismissing | Admit one presentation at a time. The explicit close and VoiceOver escape use the reducer. Keep ads suppressed until dismissal completes. |

The existing DESIGN-06 sibling banner layout is driven by the actual visible typed screen, route and work state. Only an acknowledged Home, Catalog root, or Records root can qualify. Every detail, Settings, navigation ambiguity, modal, notice and protected work state falls closed. The slot removes its spacing immediately. The existing Core policy also gates theme, education/event mode, offline, consent, fill and entitlement. Only Debug supplies a slot. DEV-39 owns the SDK delivery and cancellation lifecycle.

## Platform support

The app deployment target is iOS 16. `NavigationStack`, `navigationDestination`, `ScrollViewReader`, the presentation APIs and existing back and accessibility controls compile with that deployment target. The app uses its private preference checkpoint across relaunches; the navigation shell does not depend on scene-only storage restoration. Existing camera suppression remains guarded for iOS 18 and supported hardware. The floor-runtime restriction and available device evidence are tracked independently in [DEV-02 verification](DEV-02_VERIFICATION.md). See [Apple navigation availability](https://developer.apple.com/documentation/swiftui/migrating-to-new-navigation-types) and [Xcode support matrix](https://developer.apple.com/xcode/system-requirements/).
