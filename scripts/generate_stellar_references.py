#!/usr/bin/env python3
"""Generate small offline HIP2/ERFA numeric fixtures. Requires astropy 6.0.1 and pyerfa 2.0.1.5."""
import argparse
import csv
import hashlib
from io import StringIO
import json
import math
from pathlib import Path

import astropy
from astropy import units as u
from astropy.coordinates import BarycentricMeanEcliptic, SkyCoord
from astropy.time import Time
import erfa

from generate_astronomy_references import SITES, utc

ESA = "https://gea.esac.esa.int/tap-server/tap/sync"
TARGETS = {
    11767: "Polaris", 32349: "Sirius", 91262: "Vega", 27989: "Betelgeuse",
    24436: "Rigel", 30438: "Canopus", 71683: "Alpha Centauri A", 87937: "Barnard's Star",
}
QUERY = ("SELECT TOP 10 * FROM public.hipparcos_newreduction WHERE hip IN "
         "(11767,32349,91262,27989,24436,30438,71683,87937)")
PLACES = ["Tokyo", "Greenwich", "Sydney", "Singapore", "McMurdo", "DateLine"]
STAMPS = ["1999-01-01T00:00:00", "2000-01-01T12:00:00", "2024-02-29T14:02:00",
          "2026-12-12T00:00:00", "2035-01-01T00:00:00", "2050-12-31T23:00:00"]
DEG = math.pi / 180


def fetch_catalog(cache):
    # Gaia archive TAP serves CSV. Preserve its raw bytes only in the local cache.
    from datetime import datetime, timezone
    from urllib.parse import urlencode
    from urllib.request import Request, urlopen
    params = dict(REQUEST="doQuery", LANG="ADQL", FORMAT="csv", QUERY=QUERY)
    target = cache / "hip2.csv"
    date = cache / "hip2.date"
    if not target.exists():
        url = ESA + "?" + urlencode(params)
        with urlopen(Request(url, headers={"User-Agent": "Starry Observation DEV-05/1.0"}), timeout=30) as result:
            target.write_bytes(result.read())
        date.write_text(datetime.now(timezone.utc).date().isoformat())
    raw = target.read_bytes()
    source = dict(endpoint=ESA, parameters=params, retrievedUTC=date.read_text(),
                  rawSHA256=hashlib.sha256(raw).hexdigest(), catalogue="I/311 HIP2, van Leeuwen 2007, 2007A&A...474..653V")
    return list(csv.DictReader(StringIO(raw.decode()))), source


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cache", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args()
    args.cache.mkdir(parents=True, exist_ok=True)
    rows, source = fetch_catalog(args.cache)
    by_id = {int(row["hip"]): row for row in rows}
    if set(by_id) != set(TARGETS):
        raise SystemExit("Incomplete Hipparcos reference")
    stars = []
    epoch = erfa.epj2jd(1991.25)
    j2000 = erfa.epj2jd(2000.0)
    for hip, name in TARGETS.items():
        row = by_id[hip]
        ra, dec, pm_ra, pm_dec, parallax, uncertainty = (
            float(row[key]) for key in ("ra", "dec", "pm_ra", "pm_de", "plx", "e_plx"))
        if parallax / uncertainty < 5:
            raise SystemExit("Reference sample needs a positive, well measured parallax")
        # HIP alpha-star proper motion -> coordinate RA derivative in rad/Julian year.
        r, d, pr, pd, px, rv = erfa.pmsafe(ra * DEG, dec * DEG,
            pm_ra * DEG / (3_600_000 * math.cos(dec * DEG)), pm_dec * DEG / 3_600_000,
            parallax / 1000, 0, *epoch, *j2000)
        points = []
        for stamp in STAMPS:
            t = Time(stamp, scale="utc")
            for site in PLACES:
                lat, lon, height = SITES[site]
                az, zd, _, dec_obs, ra_obs, eo = erfa.atco13(r, d, pr, pd, px, rv, t.jd1, t.jd2,
                    0, lon * DEG, lat * DEG, height, 0, 0, 0, 10, 0, 0.55)
                # Observed CIO-based RA minus equation of origins gives true equinox-of-date RA.
                points.append([utc(stamp).timestamp(), site, float((ra_obs - eo) / DEG % 360),
                               float(dec_obs / DEG), float(az / DEG), float(90 - zd / DEG)])
        stars.append(dict(hip=hip, name=name, astrometry=[ra, dec, pm_ra, pm_dec, parallax, uncertainty], points=points))
    frames = []
    for ra, dec in [(0.01, 0), (359.99, -23), (120, 89.9), (15.2, -89.9), (123.4, -21.3), (270, 65)]:
        icrs = SkyCoord(ra=ra * u.deg, dec=dec * u.deg, frame="icrs")
        gal = icrs.galactic
        ecl = icrs.transform_to(BarycentricMeanEcliptic(equinox=Time("J2000")))
        frames.append([ra, dec, gal.l.deg, gal.b.deg, ecl.lon.deg, ecl.lat.deg])
    times = []
    for stamp in STAMPS[:4]:
        t = Time(stamp, scale="utc")
        ut1 = t.utc.jd2 + 0.123 / 86400
        gast = erfa.gst06a(t.utc.jd1, ut1, t.tt.jd1, t.tt.jd2)
        times.append([utc(stamp).timestamp(), float(t.utc.jd), float(t.tt.jd), float(gast / DEG)])
    args.output.write_text(json.dumps(dict(schema=1, source=source, erfa=erfa.__version__,
        astropy=astropy.__version__, sites={key: SITES[key] for key in PLACES}, stars=stars, frames=frames,
        timeChecks=times), ensure_ascii=False, separators=(",", ":")) + "\n")


if __name__ == "__main__":
    main()
