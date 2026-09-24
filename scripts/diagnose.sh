#!/bin/bash
set -euo pipefail
PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PROJECT_ROOT"
mkdir -p build-logs
REPORT="$PROJECT_ROOT/build-logs/diagnostics-$(date +%Y%m%d-%H%M%S).txt"
{
    echo "OpenNotch local build diagnostics"
    date
    sw_vers
    uname -m
    xcode-select -p || true
    xcrun swift --version || true
    if [[ -d dist/OpenNotch.app ]]; then
        codesign -dv dist/OpenNotch.app 2>&1 || true
        plutil -lint dist/OpenNotch.app/Contents/Info.plist || true
    fi
} > "$REPORT"
echo "Saved: $REPORT"
echo "This report contains tool versions and build paths; no notes, tasks, credentials or calendar data."
