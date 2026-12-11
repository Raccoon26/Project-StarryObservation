# Astronomy time systems

Supported input instants are **1999-01-01 UTC inclusive through 2051-01-01 UTC exclusive**. The wrapper rejects non-finite and out-of-domain input. This is an explicit validation envelope, sampled across endpoints and representative dates. It is narrower than the upstream ephemeris' general validity claim.

| Scale | Policy |
|---|---|
| UTC | Foundation Date / POSIX civil seconds. Julian date uses the noon convention and MJD subtracts 2,400,000.5. The explicit calendar initializer rejects invalid dates and the leap label 23:59:60. |
| UT1 | Apply supplied DUT1 in seconds. Absent measured EOP, the default DUT1 = 0 is explicitly marked as an approximation. This contributes up to about 13.5 arcseconds of rotation under the historic ±0.9 s tolerance. |
| TT | TT = UTC + published TAI−UTC + 32.184 SI seconds. Effective leap steps from 1999 onward are explicit. No future leap events are generated. After the last verified announcement boundary the previous offset is held as a provisional estimate. |
| TDB | Report the leading annual and semiannual geocentric TDB−TT terms. The upstream ephemeris evaluates using TT, with a periodic TT/TDB difference of about two milliseconds at most for this approximation. |
| ΔT | Report TT−UT1. Upstream event trial times use the pinned Espenak–Meeus relation. Geocentric longitude event results are converted back from solved TT through the leap table. Rise/set and meridian results use the solver's UT and supplied DUT1 convention. |

J2000.0 is JD 2451545.0 **TT**. Noon UTC on the same civil date is JD 2451545.0 **UTC** and has a later TT. Greenwich apparent sidereal angles use the pinned engine's precession/nutation and Earth rotation. East longitude is added for local sidereal angle. Double arithmetic and typed API names separate degree and hour values.

Local dates use the explicit Foundation Gregorian calendar and its timezone database. A civil day is a half-open interval, including 23/25-hour DST cases. Display timezone and locale never alter physical instants. The offline model does not acquire fresh UT1, polar motion or leap announcements. [IERS Bulletin C 72](https://datacenter.iers.org/data/html/bulletinc-072.html) · [SOFA](https://www.iausofa.org/)
