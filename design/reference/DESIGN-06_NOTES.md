# DESIGN-06 Rev.1 — ad placement correction

Status: reference mockups for review; no live ads or StoreKit validation yet.

- 25/26: existing 1290×2796 purchase/restore references retained. Restore success is illustrative only.
- 28_home_ad_free.png: original 863×1822 home reference retained unchanged.
- 27_home_with_banner.png: 863×1966 expanded layout reference. The original ad-free image pixels are preserved exactly above and below the inserted 144px banner band; recent records and observing tips are fully visible in this extended reference. It is not a fixed device viewport or a requirement to show every card at once.
- 00_design06_overview.png: updated contact sheet of these four actual references.
- In SwiftUI, use one shared scrolling content view for both states, and a separate bottom banner layout sibling above the tab bar. Reserve the banner height and noninteractive separation in the actual layout, never ZStack overlay/negative padding over content. Scroll all content including the last card fully above the banner. Keep native typography, card sizes and hit targets; do not shrink, remove or cover content for ads. Collapse the entire ad slot when ineligible, including its dedicated spacing. If space is insufficient, suppress ads.
- Advertisements are allowed only on home, encyclopedia list and records list. Hide while offline, no fill, unconsented, entitlement unresolved/owned, red night mode, education/event mode and protected routes. No ad SDK activity during capture, AR, navigation, editing, processing or safety dialogs.
- The banner label is a placeholder for layout reference only. Do not display a fake ad in production or when no real ad is available. Use five tabs: ホーム / 星図 / 撮影 / 図鑑 / 記録; normalize the old reference label 星空 to 星図.
- Tests: compact/large displays, Dynamic Type, RTL, banner shown/hidden/resized, scroll to last card, tap last card and tab buttons, ad-free/offline/recovery. Assert no overlap or inaccessible content and no layout gap when ads are absent. Check actual SDK dimensions and consent.
- UI_SPEC.md and DESIGN_TOKENS.json updated from previous DESIGN-06 package. Preserve any newer repository edits. Generated alternate art was not adopted because the existing home design is the anchor. No GitHub edits made.
