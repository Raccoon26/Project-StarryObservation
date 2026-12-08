#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
scratch="$(mktemp -d "${TMPDIR:-/tmp}/starry-check.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT HUP INT TERM
python3 scripts/audit_design.py
swift test --scratch-path "$scratch"
swift run --scratch-path "$scratch" SyntheticStack 7 5 3
git diff --check
