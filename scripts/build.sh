#!/bin/bash
set -euo pipefail
PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$PROJECT_ROOT"
# Optional: `bash scripts/build.sh --install` puts the finished app in /Applications (or $OPENNOTCH_INSTALL_DIR)
# and removes the copy in dist/, so only one OpenNotch is left on the Mac.
INSTALL=0
for arg in "$@"; do
    case "$arg" in
        --install) INSTALL=1 ;;
        *) echo "Unknown option: $arg (the only option is --install)"; exit 1 ;;
    esac
done
INSTALL_DIR="${OPENNOTCH_INSTALL_DIR:-/Applications}"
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
echo "Copying translations..."
for dir in Resources/Localization/*.lproj; do
    [[ -d "$dir" ]] || continue
    rm -rf "$APP_PATH/Contents/Resources/$(basename "$dir")"
    cp -R "$dir" "$APP_PATH/Contents/Resources/"
done
echo "Copying license notices..."
mkdir -p "$APP_PATH/Contents/Resources/Licenses"
cp LICENSE "$APP_PATH/Contents/Resources/Licenses/OpenNotch-LICENSE.txt"
cp THIRD_PARTY_NOTICES.md "$APP_PATH/Contents/Resources/Licenses/THIRD_PARTY_NOTICES.md"
cp Vendor/mediaremote-adapter/LICENSE "$APP_PATH/Contents/Resources/Licenses/mediaremote-adapter-LICENSE.txt"
echo "Generating the application icon..."
ICON_SET="$PROJECT_ROOT/.build/OpenNotchIcon.iconset"
xcrun swift scripts/generate-icon.swift "$ICON_SET"
/usr/bin/iconutil -c icns "$ICON_SET" -o "$APP_PATH/Contents/Resources/OpenNotch.icns"
chmod 755 "$APP_PATH/Contents/MacOS/OpenNotch"
plutil -lint "$APP_PATH/Contents/Info.plist"
# Sign with a stable certificate when one exists, so macOS keeps Calendar, Reminders, Accessibility and
# Bluetooth permissions across rebuilds (ad-hoc signatures change with every build, so permissions reset).
# Override with OPENNOTCH_SIGN_IDENTITY; otherwise the first "Apple Development" identity (from an Apple ID
# added in Xcode > Settings > Accounts) is used, falling back to ad-hoc.
SIGN_IDENTITY="${OPENNOTCH_SIGN_IDENTITY:-$(security find-identity -v -p codesigning 2>/dev/null | awk -F'"' '/Apple Development/ {print $2; exit}')}"
if [[ -n "$SIGN_IDENTITY" ]]; then
    echo "Signing with: $SIGN_IDENTITY"
    codesign --force --sign "$SIGN_IDENTITY" --timestamp=none "$APP_PATH/Contents/Resources/MediaRemoteAdapter.framework"
    codesign --force --sign "$SIGN_IDENTITY" --timestamp=none --entitlements Resources/OpenNotch.entitlements "$APP_PATH"
else
    echo "Signing ad-hoc (no Apple Development certificate found): macOS will forget permissions after each rebuild."
    codesign --force --sign - --entitlements Resources/OpenNotch.entitlements "$APP_PATH"
fi
codesign --verify --strict --verbose=2 "$APP_PATH"
echo "Created: $APP_PATH"
echo "Build log: $LOG_FILE"
if [[ "$INSTALL" == 1 ]]; then
    DEST="$INSTALL_DIR/OpenNotch.app"
    STAGING="$INSTALL_DIR/.OpenNotch-installing.app"
    if [[ ! -w "$INSTALL_DIR" ]]; then
        echo "Can't write to $INSTALL_DIR. The built app is still at $APP_PATH; drag it to Applications yourself."
        exit 1
    fi
    echo "Installing to $DEST..."
    rm -rf "$STAGING"
    ditto "$APP_PATH" "$STAGING"
    codesign --verify --strict "$STAGING"
    BUILT_VERSION="$(defaults read "$APP_PATH/Contents/Info.plist" CFBundleShortVersionString)"
    [[ "$(defaults read "$STAGING/Contents/Info.plist" CFBundleShortVersionString)" == "$BUILT_VERSION" ]]
    rm -rf "$DEST"
    mv "$STAGING" "$DEST"
    # Only now that the installed copy is verified is the dist copy removed, so no second OpenNotch is left behind.
    rm -rf "$APP_PATH"
    echo "Installed OpenNotch $BUILT_VERSION: $DEST (the copy in dist/ was removed)."
    [[ -n "${NO_REVEAL:-}" ]] || open "$DEST"
    echo "Setup guide: $PROJECT_ROOT/docs/SETUP.md"
    exit 0
fi
echo "Open dist/OpenNotch.app to try it. Copy it to Applications before enabling Launch at Login."
echo "Tip: bash scripts/build.sh --install puts the app in Applications for you and leaves no extra copy in dist/."
echo "Setup guide: $PROJECT_ROOT/docs/SETUP.md"
echo "Capture native UI after launch testing: bash scripts/capture-ui.sh"
[[ -n "${NO_REVEAL:-}" ]] || open -R "$APP_PATH"
