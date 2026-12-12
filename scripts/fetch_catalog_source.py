#!/usr/bin/env python3
"""Fetch one pinned source to an external developer workspace."""

import argparse
import os
import tempfile
from pathlib import Path
from urllib.error import URLError
from urllib.request import HTTPRedirectHandler, Request, build_opener

from catalog_import import REGISTRY
from catalog_sources import APPROVED, ROOT, check_raw, https, load_json, require, validate_registry


class HTTPSRedirect(HTTPRedirectHandler):
    def redirect_request(self, request, fp, code, message, headers, new_url):
        require(https(new_url), "unsafe download redirect")
        return super().redirect_request(request, fp, code, message, headers, new_url)


def acquire(source, destination, *, review=False, opener=None):
    require(source["review_status"] in APPROVED or
            review and source["review_status"] in {"REFERENCE_ONLY", "REVIEW_PENDING"},
            "source fetch is not authorized for the requested scope")
    require(source["artifact_sha256"] and type(source["raw_size"]) is int and https(source["artifact_url"]),
            "source has no pinned download")
    destination = Path(destination).resolve()
    require(ROOT != destination and ROOT not in destination.parents, "store downloaded raw data outside the repository")
    require(not destination.exists(), "destination already exists")
    request = Request(source["artifact_url"], headers={"User-Agent":"StarryObservation DATA-01 source audit"})
    opener = opener or build_opener(HTTPSRedirect())
    with tempfile.NamedTemporaryFile(dir=destination.parent, prefix=".starry-source-", delete=False) as output:
        staged = Path(output.name)
        try:
            with opener.open(request, timeout=45) as response:
                require(https(response.geturl()), "download was redirected away from HTTPS")
                size = 0
                for chunk in iter(lambda: response.read(256 * 1024), b""):
                    size += len(chunk)
                    require(size <= source["raw_size"], "response exceeded the pinned source size")
                    output.write(chunk)
            output.flush()
            receipt = check_raw(staged, source)
            os.link(staged, destination)
            return receipt
        finally:
            staged.unlink(missing_ok=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source")
    parser.add_argument("output", type=Path)
    parser.add_argument("--review", action="store_true", help="allow a pinned development-review source")
    args = parser.parse_args()
    try:
        registry = validate_registry(load_json(REGISTRY))
        size, fingerprint = acquire(registry[args.source],args.output,review=args.review)
    except (KeyError, OSError, URLError, ValueError) as error:
        parser.exit(1, f"Source acquisition failed: {error}\n")
    print(f"{args.source} {size} bytes sha256={fingerprint}")


if __name__ == "__main__":
    main()
