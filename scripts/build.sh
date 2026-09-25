#!/bin/bash
set -euo pipefail
PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PROJECT_ROOT"
if [[ "$(uname -s)" != "Darwin" ]]; then
    echo "OpenNotch requires a Mac with Xcode or Apple Command Line Tools."
    exit 1
fi
if ! xcrun --find swift >/dev/null 2>&1; then
    echo "Install or open Xcode once, then select its Command Line Tools in Xcode Settings > Locations."
    exit 1
fi
# Match the app itself (no arguments), not `OpenNotch --agent-hook` helpers waiting on an approval.
if pgrep -f 'MacOS/OpenNotch$' >/dev/null; then
    echo "Quit the running OpenNotch app before rebuilding. Your saved data will remain intact."
    exit 1
fi
mkdir -p build-logs
LOG_FILE="$PROJECT_ROOT/build-logs/build-$(date +%Y%m%d-%H%M%S).log"
exec > >(tee "$LOG_FILE") 2>&1
trap 'echo "Build stopped. Review the error above and the log: $LOG_FILE"' ERR
echo "OpenNotch: validating and building on this Mac"
sw_vers
xcrun swift --version
echo "Running core tests (also compiles the native sources)..."
xcrun swift test
echo "Building release executable..."
xcrun swift build -c release
BIN_PATH="$(xcrun swift build -c release --show-bin-path)"
APP_PATH="$PROJECT_ROOT/dist/OpenNotch.app"
mkdir -p "$APP_PATH/Contents/MacOS" "$APP_PATH/Contents/Resources"
cp "$BIN_PATH/OpenNotch" "$APP_PATH/Contents/MacOS/OpenNotch"
cp Resources/Info.plist "$APP_PATH/Contents/Info.plist"
echo "Building the Now Playing helper (vendored mediaremote-adapter)..."
bash scripts/build-adapter.sh "$APP_PATH/Contents/Resources"
echo "Generating the application icon..."
ICON_SET="$PROJECT_ROOT/.build/OpenNotchIcon.iconset"
xcrun swift scripts/generate-icon.swift "$ICON_SET"
/usr/bin/iconutil -c icns "$ICON_SET" -o "$APP_PATH/Contents/Resources/OpenNotch.icns"
chmod 755 "$APP_PATH/Contents/MacOS/OpenNotch"
plutil -lint "$APP_PATH/Contents/Info.plist"
codesign --force --sign - --entitlements Resources/OpenNotch.entitlements "$APP_PATH"
codesign --verify --strict --verbose=2 "$APP_PATH"
echo "Created: $APP_PATH"
echo "Build log: $LOG_FILE"
echo "Open dist/OpenNotch.app to try it. Copy it to Applications before enabling Launch at Login."
echo "Mac handoff: $PROJECT_ROOT/START-HERE-MAC.md"
echo "Capture native UI after launch testing: bash scripts/capture-ui.sh"
[[ -n "${NO_REVEAL:-}" ]] || open -R "$APP_PATH"
