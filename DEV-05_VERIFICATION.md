# DEV-05 verification

Baseline `2118e0cc46d9aff56df1252ca0670b19389d6d8c`. Stage branch `dev/dev-05-astronomy-engine`. The implementation is isolated to the portable engine, the catalog reader, small independent fixtures and a Debug-only diagnostic. Results and generated builds are stored under `/tmp/starry-dev05`.

## Scientific acceptance

See [independent source definitions](EPHEMERIS_VALIDATION.md), [physical effects and acceptance](ASTRONOMY_ACCURACY.md), [time policy](ASTRONOMY_TIME_SYSTEM.md), and [performance](ASTRONOMY_BENCHMARK.md). Numerical tests distinguish reference agreement from operational data and observed sky conditions. Astronomy Engine's upstream tests and independent JPL/USNO/ERFA checks are tracked separately.

## Integration and scope

New portable Swift tests exercise independent references, vectors and singularities, ephemeris events, fixed geometry, date/DST, range/refraction, storage adapter provenance, repeated streaming and cancellation. The Debug astronomy case calls the actual C-backed engine and compares Tokyo Sun and Moon against JPL on the simulator and supported device. It runs a repeated streaming workload off the UI executor. The Release verifier checks iOS 18.0 metadata, the MIT notice and Debug/test-fixture exclusion.

R01–R11, all 62 roadmap stages, the user DB v3 and H00-01–12 remain tracked. DEV-06/07 and DEV-09–11 retain hardware, sky-rendering, direction and AR work. DATA-01–08 retain the licensed production catalog, orbit freshness and other data duties. DEV-12/13/14 retain observation suggestions, planning and solar safety presentation. QA-02 retains release-level astronomy and offline integration.

Local macOS Swift passed 38 XCTest and 36 Swift Testing cases, including 14 new astronomy cases. The pinned upstream C self-contained time, date, geoid, refraction, season, lunar eclipse and regression checks ran independently. Early comparison revealed singular pole azimuths and a J2000-versus-ICRS galactic convention offset. Polar altitude is now verified separately and the ICRS Galactic System II orientation passes the independent frame test. Current-head CI, iOS runtime executions and final PR disposition are recorded as they complete.
