# Astronomical coordinate conventions

| Quantity | Convention |
|---|---|
| Observer | Geodetic latitude in degrees, east-positive longitude normalized to [−180, 180), and metres above the engine's reference ellipsoid. Orthometric heights require a separate geoid conversion. |
| Equatorial catalog | Explicit ICRS and TT Julian epoch such as J1991.25 or J2000. RA value is in degrees [0,360), with a separate hours accessor. Declination is in [−90,90]. |
| Apparent equator of date | True equator and equinox of date, airless, geocentric or topocentric according to the explicit optional observer. |
| Horizon | Geometric projection of the apparent airless ray. Azimuth eastward from geographic true north. At zenith, nadir, and exact poles a direction without a defined azimuth has nil. Inverse operations reject incomplete nonvertical directions and equatorial-longitude singularities. |
| Ecliptic | Solar-system output is true ecliptic/equinox of date. An independent J2000 mean ecliptic rotation is available for ICRS directions. |
| Galactic | ICRS orientation to Galactic System II as used by SOFA. Loop-back uses the transpose of the fixed orthonormal matrix. |
| Distances | Solar-system distance in au. Diameter uses reference equatorial radii for disks, with rings excluded. Approximate one-way light time derives from ray length and the speed of light. |

A standard-atmosphere apparent elevation is a separate display field above the low-elevation model cutoff. No measured pressure, temperature, weather or terrain is inferred. Upper-limb sunrise, sunset, moonrise and moonset use the upstream standard-atmosphere limb correction once. Other contact searches use airless center altitude. Civil, nautical and astronomical twilight use center thresholds of −6°, −12° and −18°. A horizon interval describes geometry only.

Catalog v1 keeps source, epoch, distance and uncertainty. `CatalogAstrometry.stellarInput()` accepts ICRS with a Julian epoch. It applies proper motion only with an explicit source convention `mu-alpha-cos-delta` or `d-alpha-dt` declared in field provenance. Unknown motion and astrometry remain limited or unavailable. Persistent schema versions and user DB v3 are independent. [Accuracy](ASTRONOMY_ACCURACY.md) · [Database schema](DATABASE_SCHEMA.md)
