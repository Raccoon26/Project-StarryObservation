#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
if [ "${1:-}" != "--swift-only" ]; then
    python3 scripts/audit_design.py
    python3 scripts/audit_gates.py
    python3 scripts/generate_design_tokens.py --check
    git diff --check
fi
scratch="$(mktemp -d "${TMPDIR:-/tmp}/starry-check.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT HUP INT TERM
swift test --scratch-path "$scratch"
swift run --scratch-path "$scratch" SyntheticStack 7 5 3
