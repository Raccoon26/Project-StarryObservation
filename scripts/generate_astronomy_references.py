#!/usr/bin/env python3
"""Explicit developer-only fetch of normalized independent astronomy references."""
import argparse
import csv
from datetime import datetime, timedelta, timezone
import hashlib
import json
from pathlib import Path
import time
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode
from urllib.request import Request, urlopen

HORIZONS = "https://ssd.jpl.nasa.gov/api/horizons.api"
USNO = "https://aa.usno.navy.mil/api/moon/phases/year"
USNO_SEASONS = "https://aa.usno.navy.mil/api/seasons"
UA = "Starry Observation DEV-05/1.0 (https://github.com/Raccoon26/Project-StarryObservation/issues)"
TARGETS = dict(sun=10, moon=301, mercury=199, venus=299, mars=499, jupiter=599,
               saturn=699, uranus=799, neptune=899, pluto=999)
# Public representative coordinates and two synthetic geographic poles.
SITES = dict(Tokyo=(35.6895, 139.6917, 40), Seoul=(37.5665, 126.9780, 38),
             Greenwich=(51.4779, 0, 46), Sydney=(-33.8688, 151.2093, 58),
             Singapore=(1.3521, 103.8198, 15), Quito=(-0.1807, -78.4678, 2850),
             CapeTown=(-33.9249, 18.4241, 20), Tromso=(69.6492, 18.9553, 9),
             McMurdo=(-77.8419, 166.6863, 10), NorthPole=(90, 0, 0),
             SouthPole=(-90, 0, 0), DateLine=(-16.1, -179.98, 21))
DATES = ["1999-01-01T00:00:00", "2000-01-01T12:00:00", "2024-02-29T14:02:00",
         "2026-03-20T15:05:00", "2026-06-21T05:02:00", "2026-12-12T00:00:00",
         "2035-01-01T00:00:00", "2050-12-31T23:00:00"]
EVENT_SITES = [
    ("Tokyo", "2026-03-20"), ("Sydney", "2026-06-21"),
    ("Tromso", "2026-06-21"), ("Tromso", "2026-12-21"),
    ("DateLine", "2026-12-12"), ("Greenwich", "2026-12-12"),
]


def utc(s):
    return datetime.fromisoformat(s).replace(tzinfo=timezone.utc)


def fetch(endpoint, params, cache):
    url = endpoint + "?" + urlencode(params)
    key = hashlib.sha256(url.encode()).hexdigest()
    file = cache / (key + ".json")
    metadata = cache / (key + ".date")
    if not file.exists():
        for attempt in range(3):
            try:
                with urlopen(Request(url, headers={"User-Agent": UA}), timeout=35) as response:
                    contents = response.read()
                parsed = json.loads(contents)
                if parsed.get("error"):
                    raise ValueError(parsed["error"])
                file.write_bytes(contents)
                metadata.write_text(datetime.now(timezone.utc).date().isoformat())
                time.sleep(0.3)
                break
            except HTTPError as error:
                if error.code not in (429, 500, 502, 503, 504) or attempt == 2:
                    raise
                time.sleep(max(3 * 2**attempt, int(error.headers.get("Retry-After", "0"))))
            except URLError:
                if attempt == 2:
                    raise
                time.sleep(3 * 2**attempt)
    contents = file.read_bytes()
    return json.loads(contents), dict(endpoint=endpoint, parameters=params,
                                      retrievedUTC=metadata.read_text(),
                                      rawSHA256=hashlib.sha256(contents).hexdigest())


def horizons(target, site, quantities, cache, **schedule):
    args = dict(COMMAND=str(TARGETS[target]), CENTER="500@399", EPHEM_TYPE="OBSERVER",
                MAKE_EPHEM="YES", OBJ_DATA="YES", CSV_FORMAT="YES", ANG_FORMAT="DEG",
                TIME_TYPE="UT", APPARENT="AIRLESS", EXTRA_PREC="YES", QUANTITIES=quantities, **schedule)
    if site:
        lat, lon, elevation = site
        args.update(CENTER="coord@399", COORD_TYPE="GEODETIC",
                    SITE_COORD=f"{lon},{lat},{elevation / 1000}")
    params = {"format": "json", **{k: "'" + v + "'" for k, v in args.items()}}
    if "TLIST" in args:
        params["TLIST"] = args["TLIST"]
    data, metadata = fetch(HORIZONS, params, cache)
    result = data["result"]
    start, sep, rows = result.partition("$$SOE")
    if not sep:
        raise ValueError(result[-900:])
    metadata["signature"] = data["signature"]
    metadata["model"] = [line.strip() for line in start.splitlines()
                         if line.startswith(("Target body name:", "Center body name:"))]
    return list(csv.reader(rows.split("$$EOE")[0].strip().splitlines(),
                           skipinitialspace=True)), metadata


def event_rows(cache):
    generated = []
    for name, day in EVENT_SITES:
        lat, lon, _ = SITES[name]
        start = utc(day)
        stop = start + timedelta(days=1)
        for target in ("sun", "moon"):
            rows, source = horizons(target, (lat, lon, 0), "4,13", cache, START_TIME=start.strftime("%Y-%m-%d"),
                                    STOP_TIME=stop.strftime("%Y-%m-%d"), STEP_SIZE="5 m")
            altitudes = [float(row[4]) for row in rows]
            semidiameters = [float(row[5]) / 7200 for row in rows]
            kinds = ["rise", "set"]
            if target == "sun":
                kinds += ["civilDawn", "civilDusk", "nauticalDawn", "nauticalDusk", "astronomicalDawn",
                          "astronomicalDusk"]
            for kind in kinds:
                if kind in ("rise", "set"):
                    levels = [alt + 34 / 60 + radius for alt, radius in zip(altitudes, semidiameters)]
                else:
                    threshold = next(bound for prefix, bound in (("civil", 6), ("nautical", 12),
                                                                  ("astronomical", 18)) if kind.startswith(prefix))
                    levels = [alt + threshold for alt in altitudes]
                rising = kind == "rise" or kind.endswith("Dawn")
                roots = [start.timestamp() + (i - first / (second - first)) * 300
                         for i, (first, second) in enumerate(zip(levels, levels[1:]))
                         if (first < 0 <= second if rising else first > 0 >= second)]
                generated.append(dict(body=target, site=name, start=start.timestamp(), kind=kind,
                                      expected=roots[0] if roots else None, crossings=len(roots), source=source))
    return generated


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cache", required=True, type=Path)
    parser.add_argument("--output", required=True, type=Path)
    args = parser.parse_args()
    args.cache.mkdir(parents=True, exist_ok=True)
    dates = " ".join(f"{utc(d).timestamp() / 86400 + 2440587.5:.10f}" for d in DATES)
    series = []
    for name, site in [(None, None), *SITES.items()]:
        targets = TARGETS if name is None or name in ("Tokyo", "Sydney", "Singapore", "Tromso") else ("sun", "moon")
        for target in targets:
            q = "2,4,20" if site else "2,20"
            rows, source = horizons(target, site, q, args.cache, TLIST=dates, TLIST_TYPE="JD")
            if len(rows) != len(DATES):
                raise ValueError(f"Unexpected sample count for {name} / {target}: {len(rows)}")
            width = 5 if site else 3
            points = [[utc(d).timestamp(), *map(float, row[3:3+width])] for d, row in zip(DATES, rows)]
            series.append(dict(body=target, site=name, points=points, source=source))
    phases = []
    for year in (2000, 2026, 2050):
        data, source = fetch(USNO, {"year": year}, args.cache)
        for row in data["phasedata"][:8]:
            stamp = f"{row['year']:04}-{row['month']:02}-{row['day']:02}T{row['time']}:00"
            phases.append(dict(phase=row["phase"], instant=utc(stamp).timestamp(), source=source))
    seasons = []
    for year in (2000, 2026, 2050):
        data, source = fetch(USNO_SEASONS, {"year": year, "tz": 0}, args.cache)
        angles = {3: 0, 6: 90, 9: 180, 12: 270}
        for row in data["data"]:
            if row["phenom"] in ("Equinox", "Solstice"):
                stamp = f"{row['year']:04}-{row['month']:02}-{row['day']:02}T{row['time']}:00"
                seasons.append(dict(longitude=angles[row["month"]], instant=utc(stamp).timestamp(), source=source))
    out = dict(schema=1, sites=SITES, series=series, events=event_rows(args.cache), phases=phases, seasons=seasons)
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(out, ensure_ascii=False, separators=(",", ":")) + "\n")


if __name__ == "__main__":
    main()
