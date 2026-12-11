# Astronomy accuracy and physical corrections

## Applied effects

| Effect | Solar system | Stellar/deep sky |
|---|---|---|
| Earth rotation | Apparent sidereal angle with explicit DUT1 policy | Prepared apparent sidereal angle with the same policy |
| Precession and nutation | True equator/equinox of date | Shared rotation basis per context |
| Light-time | Upstream retarded-time solar-system model | Catalog positions and measured proper motion describe arrival-time astrometry. No dynamic relativistic stellar light-time solution. |
| Annual aberration | Upstream aberration mode according to body model | Observer barycentric velocity |
| Diurnal aberration | Omitted in upstream planetary path | Observer rotation included in the velocity |
| Angular parallax | Observe from the engine's ellipsoidal site vector, including lunar proximity | Observer barycentric displacement and a verified distance or significant positive parallax |
| Proper motion and radial velocity | Implicit in the orbital model | Explicit astrometric tangent motion and radial velocity when inputs support both |
| Polar motion and gravitational light bending | No fresh EOP or relativity correction in this wrapper | Absent. Small apparent-position differences near Sun and uncertainty at grazing horizons remain outside precision guarantees. |

Positions use 3D ray separation. Exact-pole azimuth is singular. Reference altitude and equatorial directions still exercise these sites. A positive parallax is converted into distance only with a supplied uncertainty and S/N ≥ 5. Catalog v1 does not carry parallax uncertainty in a numeric field, so its adapter uses a recognized source-provided distance or leaves this correction unavailable. Motion with unknown RA convention stays unavailable. Radial velocity absence remains visible in the returned result.

## Acceptance

The independent comparison uses limits defined before execution. Solar-system and stellar directions use **60 arcseconds**. Same-condition JPL rise/set uses **60 seconds** for solar events and **120 seconds** for lunar events. USNO Moon quarters and solar-season checks use **120 seconds** and count the reference's minute rounding. These are fixture acceptance budgets. Terrain, local atmosphere, actual near-horizon visibility, transients, updated orbital elements and end-user recommendations have separate requirements. [Samples, provenance and measured errors](EPHEMERIS_VALIDATION.md)
