# Independent ephemeris validation

No application network calls are involved. The developer generators make explicit sequential requests with a project contact User-Agent, cache raw responses outside the checkout and back off on service errors. Test-only JSON stores the request's endpoint, parameters, target, public/synthetic site, UTC instant, Horizons RAW SHA-256, retrieval date, signature and body kernel identifiers. Its byte-level SHA-256 manifest is checked by Foundation on macOS and Linux. Source dataset review and production redistribution remain separate. [Horizons API and fair use](https://ssd-api.jpl.nasa.gov/doc/index.php) · [Horizons quantities and coordinate conventions](https://ssd.jpl.nasa.gov/horizons/manual.html)

## Samples and definitions

- **528 DE441 and Horizons observer-series rows** across ten body-center targets and 12 sites plus geocenter. Geocentric apparent equator and equinox of date matches quantity 2. Topocentric compares quantities 2 and 4, with AIRLESS refraction, explicit geodetic coordinates, distance quantity 20, and UTC. Target IDs are 10, 301, 199, 299, 499, 599, 699, 799, 899 and 999. For outer-planets only, the analytical engine's model can approximate the system barycenter; this residual is included in observed error.
- **60 JPL event classifications**, including 48 contact times and 12 with no sampled crossing. For the sea-level reference, interpolate five-minute airless altitude samples. Standard Sun/Moon rise/set uses altitude + nominal 34 arcminutes + JPL angular semidiameter. Twilight uses the Sun's center at −6°, −12° and −18°. Near-grazing windows and terrain require separate verification.
- **24 USNO principal Moon phases and 12 equinoxes/solstices** in 2000, 2026 and 2050. Reference times are provided to the minute. [USNO data API](https://aa.usno.navy.mil/data/api)
- **288 stellar placements**, eight Hipparcos new-reduction stars over six dates and six sites. ESA Gaia TAP provides the small I/311 astrometry sample. Its epoch is J1991.25 TT; proper motion uses `μᵅ cos δ`, declination motion, mas/year and positive parallax with uncertainties. ERFA pmsafe and atco13 (PyERFA 2.0.1.5) independently propagate and compute apparent airless directions with DUT1 and polar motion set to zero for this controlled comparison. Radial velocity is zero on both sides for lack of a measured input in this sample. Astropy 6.0.1 adds six galactic/ecliptic frame cases; ERFA provides four time/sidereal cases with specified DUT1. ERFA warns that the distant future UTC year is provisional; these rows are retained and labeled accordingly. [ESA HIP2 field definitions](https://gea.esac.esa.int/archive/documentation/GDR2/Gaia_archive/chap_datamodel/sec_dm_external_catalogues/ssec_dm_hipparcos_newreduction.html)

Reference samples cover UTC year boundaries, J2000, leap day, equinox/solstice, the international date line, equatorial, northern/southern and polar locations, current year and future dates. At exact geographic poles azimuth is undefined in the app's true-north convention. Those 32 rows still contribute apparent equatorial vector and separately reported altitude comparisons. No failed ordinary vector sample was discarded.

`swift test --filter AstronomyReferenceTests` prints count, mean, RMS, P50, P95, P99 and max per target group. Distances are compared separately. The independent angular metric is `atan2(norm(a cross b), a dot b)` between unit rays. Event metrics use absolute seconds against the explicitly stated conditions.

## Measured errors

The angular values below are arcseconds. Horizon rows exclude only singular pole azimuths, checked separately as altitude residuals. Every ordinary horizon/equatorial comparison stayed within 60 arcseconds.

| Result | N | Mean | RMS | P50 | P95 | P99 | Max |
|---|---:|---:|---:|---:|---:|---:|---:|
| sun/geo | 8 | 0.994 | 1.179 | 0.727 | 2.352 | 2.352 | 2.352 |
| sun/topo-equatorial | 96 | 1.015 | 1.197 | 0.834 | 2.352 | 2.596 | 2.596 |
| sun/horizon | 80 | 2.932 | 4.200 | 1.656 | 10.028 | 10.988 | 10.988 |
| moon/geo | 8 | 1.060 | 1.173 | 1.188 | 1.549 | 1.549 | 1.549 |
| moon/topo-equatorial | 96 | 1.073 | 1.179 | 1.226 | 1.703 | 1.817 | 1.817 |
| moon/horizon | 80 | 3.250 | 4.215 | 2.410 | 8.860 | 9.727 | 9.727 |
| mercury/geo | 8 | 2.893 | 3.197 | 2.249 | 5.042 | 5.042 | 5.042 |
| mercury/topo-equatorial | 32 | 2.940 | 3.246 | 2.433 | 5.172 | 5.178 | 5.178 |
| mercury/horizon | 32 | 3.860 | 4.290 | 3.677 | 7.537 | 8.569 | 8.569 |
| venus/geo | 8 | 1.912 | 2.193 | 2.340 | 3.144 | 3.144 | 3.144 |
| venus/topo-equatorial | 32 | 1.944 | 2.218 | 2.382 | 3.261 | 3.273 | 3.273 |
| venus/horizon | 32 | 3.604 | 4.634 | 3.442 | 10.081 | 10.975 | 10.975 |
| mars/geo | 8 | 1.758 | 2.380 | 1.078 | 5.470 | 5.470 | 5.470 |
| mars/topo-equatorial | 32 | 1.759 | 2.418 | 1.059 | 5.649 | 5.762 | 5.762 |
| mars/horizon | 32 | 3.796 | 5.171 | 1.976 | 11.059 | 11.929 | 11.929 |
| jupiter/geo | 8 | 3.921 | 4.360 | 2.714 | 7.444 | 7.444 | 7.444 |
| jupiter/topo-equatorial | 32 | 3.999 | 4.409 | 2.960 | 7.384 | 7.458 | 7.458 |
| jupiter/horizon | 32 | 5.657 | 7.447 | 4.214 | 16.452 | 17.097 | 17.097 |
| saturn/geo | 8 | 6.927 | 7.591 | 7.037 | 10.456 | 10.456 | 10.456 |
| saturn/topo-equatorial | 32 | 6.829 | 7.516 | 7.117 | 10.264 | 10.454 | 10.454 |
| saturn/horizon | 32 | 8.558 | 8.747 | 7.872 | 11.769 | 12.011 | 12.011 |
| uranus/geo | 8 | 8.170 | 9.801 | 4.990 | 19.373 | 19.373 | 19.373 |
| uranus/topo-equatorial | 32 | 8.127 | 9.769 | 5.062 | 19.292 | 19.373 | 19.373 |
| uranus/horizon | 32 | 7.324 | 8.962 | 4.990 | 19.730 | 19.802 | 19.802 |
| neptune/geo | 8 | 11.570 | 12.325 | 11.714 | 15.220 | 15.220 | 15.220 |
| neptune/topo-equatorial | 32 | 11.594 | 12.365 | 11.863 | 15.317 | 15.376 | 15.376 |
| neptune/horizon | 32 | 13.261 | 14.004 | 14.987 | 18.653 | 19.472 | 19.472 |
| pluto/geo | 8 | 1.695 | 2.179 | 1.342 | 4.798 | 4.798 | 4.798 |
| pluto/topo-equatorial | 32 | 1.591 | 2.094 | 1.346 | 4.722 | 4.741 | 4.741 |
| pluto/horizon | 32 | 4.160 | 5.375 | 2.976 | 10.777 | 11.840 | 11.840 |
| sun/exact-pole-altitude | 16 | 0.549 | 0.608 | 0.355 | 0.939 | 0.939 | 0.939 |
| moon/exact-pole-altitude | 16 | 0.306 | 0.368 | 0.275 | 0.663 | 0.663 | 0.663 |
| star/HIP11767/equator | 36 | 0.041 | 0.046 | 0.035 | 0.076 | 0.076 | 0.076 |
| star/HIP11767/horizon | 36 | 0.041 | 0.045 | 0.034 | 0.075 | 0.075 | 0.075 |
| star/HIP24436/equator | 36 | 0.063 | 0.071 | 0.047 | 0.109 | 0.109 | 0.109 |
| star/HIP24436/horizon | 36 | 0.028 | 0.030 | 0.024 | 0.048 | 0.048 | 0.048 |
| star/HIP27989/equator | 36 | 0.069 | 0.079 | 0.047 | 0.117 | 0.117 | 0.117 |
| star/HIP27989/horizon | 36 | 0.027 | 0.030 | 0.019 | 0.050 | 0.050 | 0.050 |
| star/HIP30438/equator | 36 | 0.037 | 0.041 | 0.033 | 0.059 | 0.059 | 0.059 |
| star/HIP30438/horizon | 36 | 0.039 | 0.044 | 0.030 | 0.078 | 0.078 | 0.078 |
| star/HIP32349/equator | 36 | 0.060 | 0.069 | 0.046 | 0.104 | 0.104 | 0.104 |
| star/HIP32349/horizon | 36 | 0.033 | 0.037 | 0.023 | 0.061 | 0.061 | 0.061 |
| star/HIP71683/equator | 36 | 0.060 | 0.069 | 0.055 | 0.122 | 0.122 | 0.122 |
| star/HIP71683/horizon | 36 | 0.034 | 0.038 | 0.027 | 0.067 | 0.067 | 0.067 |
| star/HIP87937/equator | 36 | 0.069 | 0.076 | 0.049 | 0.111 | 0.111 | 0.111 |
| star/HIP87937/horizon | 36 | 0.037 | 0.039 | 0.031 | 0.062 | 0.062 | 0.062 |
| star/HIP91262/equator | 36 | 0.048 | 0.055 | 0.044 | 0.078 | 0.078 | 0.078 |
| star/HIP91262/horizon | 36 | 0.041 | 0.043 | 0.031 | 0.064 | 0.064 | 0.064 |


Event residuals are seconds. The 12 independently classified no-crossing cases agreed. These interpolated contact comparisons hold the horizon, refraction definition and location constant.

| Result | N | Mean | RMS | P50 | P95 | P99 | Max |
|---|---:|---:|---:|---:|---:|---:|---:|
| event/moon | 10 | 0.219 | 0.279 | 0.144 | 0.582 | 0.582 | 0.582 |
| event/moon-phase | 24 | 53.965 | 58.066 | 53.275 | 88.196 | 89.830 | 89.830 |
| event/solar-season | 12 | 34.861 | 39.590 | 28.654 | 66.471 | 66.471 | 66.471 |
| event/sun | 8 | 0.156 | 0.207 | 0.096 | 0.470 | 0.470 | 0.470 |
| event/twilight | 30 | 0.199 | 0.290 | 0.137 | 0.811 | 0.913 | 0.913 |

## Reproduce

```sh
python3 -B scripts/generate_astronomy_references.py --cache /tmp/starry-reference-cache --output /tmp/solar-system.json
python3 -m venv /tmp/starry-stellar-references
/tmp/starry-stellar-references/bin/pip install astropy==6.0.1 pyerfa==2.0.1.5
/tmp/starry-stellar-references/bin/python -B scripts/generate_stellar_references.py --cache /tmp/starry-reference-cache --output /tmp/stellar.json
python3 scripts/audit_astronomy.py
swift test --scratch-path /tmp/starry-astronomy-tests --filter Astronomy
```

Review any changed kernel, source or result before publishing replacement fixtures. The emitted raw checksums describe the inputs of their recorded acquisition and can differ on later requests that include a new provider timestamp.
