# Offline sky renderer

The Sky root uses SwiftUI Canvas with the approved navy, purple, red and black palettes. StarryCore owns the projection, spherical geometry, data input and spatial culling. The canvas receives point and stroke batches, draws with GraphicsContext, and submits accessible controls and body selection through native SwiftUI views. The rendered chart has a physically fixed coordinate system in all locales.

| Layer | Work and scheduling |
|---|---|
| Ephemeris | DEV-05 Astronomy Engine C 2.1.19 calculates the ten supported topocentric positions, without refraction, on a worker. Live time refreshes at 30 s, or 60 s in the Power Saving theme. Fixed times calculate once per context. A live device fix still expires at a fixed sky time. |
| Observer | A manually entered latitude/longitude or a fresh device fix provided by the explicitly activated foreground location stream. Manual input wins. The clock, observer and direction are independent. Device and precise manual positions remain in memory. |
| Orientation | The DEV-06 coordinator retains its quaternion, frame, quality and alignment rules. Uncertain, magnetic-only and relative attitudes fall back to a manual true-north chart. Tracking is suspended on inactive routes. The map respects display rotation, and physical accuracy remains subject to S06-01. |
| Preparation | Precompute local directions, equatorial grid samples and static linework on context change. Store catalog objects in conservative 10° spherical bins and keep the snapshot immutable. Filter bins, then magnitudes, source categories, horizon and screen bounds. |
| Frame assembly | Recalculate when view geometry, heading, zoom, preferences, language or selection changes. The SwiftUI task cancels obsolete results. Label collision rejection uses measured platform sizes for chart guides and body names. Native list controls cover selection and a scroll view supports larger text. |
| Presentation | Canvas batches star shapes by color and groups grid, horizon, constellation and deep sky strokes. Out-of-frame symbols are omitted. The root remains a protected ad route without an ad slot. No camera or optical detection participates. |

## Technology choice

| Option | Disposition |
|---|---|
| SwiftUI Canvas and GraphicsContext | Selected for two-dimensional vector batches, native dark palettes, minimal platform glue, and iOS 18 compatibility. Canvas has no separate accessibility tree for its drawn content, so selection and controls have native alternatives. |
| Direct Core Graphics | CPU path generation and clipping would still be needed. Consider a lower-level raster path if profiling identifies a GraphicsContext bottleneck. |
| Metal | A future point/line backend can consume the portable scene and viewport. Introducing custom GPU pipelines has no measured benefit for the current ten-body production map. |
| Portable SIMD and Accelerate | The projection already uses SIMD3 and scalar vector math with a portable implementation. Accelerate would add an Apple-specific path to audit and requires a measurable advantage at product scale. |

View-specific input state is local. The existing manual-direction preference is shared with the direction controls. Zoom, projection, display filters and a chosen time use validated preferences. The active location stream retains its existing consent and teardown rules. Dragging or choosing a target can leave tracking without losing the explicitly active device observer while the Sky root is active. [Apple Canvas](https://developer.apple.com/documentation/swiftui/canvas) · [Core Graphics](https://developer.apple.com/documentation/coregraphics) · [Metal](https://developer.apple.com/documentation/metal)
