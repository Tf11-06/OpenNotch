#!/bin/bash
set -euo pipefail
PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PROJECT_ROOT"
APP_BINARY="$PROJECT_ROOT/dist/OpenNotch.app/Contents/MacOS/OpenNotch"
if [[ ! -x "$APP_BINARY" ]]; then
    echo "Build first with: bash scripts/build.sh"
    exit 1
fi
"$APP_BINARY" --capture-ui "$PROJECT_ROOT/build-logs/ui"
open "$PROJECT_ROOT/build-logs/ui/index.html"
