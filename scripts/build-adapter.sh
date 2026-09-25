#!/bin/bash
# Builds the vendored MediaRemoteAdapter.framework (BSD-3, ungive/mediaremote-adapter) without CMake.
# Usage: build-adapter.sh <output-dir>
set -euo pipefail
PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$PROJECT_ROOT/Vendor/mediaremote-adapter"
OUT="${1:?output directory required}"
FW="$OUT/MediaRemoteAdapter.framework"
rm -rf "$FW"; mkdir -p "$FW/Versions/A/Resources" "$FW/Versions/A/Headers"
SOURCES=(adapter/env.m adapter/get.m adapter/globals.m adapter/keys.m adapter/now_playing.m adapter/repeat.m adapter/seek.m adapter/send.m adapter/shuffle.m adapter/speed.m adapter/stream.m adapter/test.m private/MediaRemote.m utility/Debounce.m utility/helpers.m)
xcrun clang -dynamiclib -fobjc-arc -fvisibility=default -arch arm64 -arch x86_64 -mmacosx-version-min=14.0 \
    -I "$SRC/include" -I "$SRC/src" "${SOURCES[@]/#/$SRC/src/}" \
    -framework Foundation -framework AppKit -framework UniformTypeIdentifiers \
    -install_name @rpath/MediaRemoteAdapter.framework/Versions/A/MediaRemoteAdapter \
    -o "$FW/Versions/A/MediaRemoteAdapter"
cp "$SRC/include/MediaRemoteAdapter.h" "$FW/Versions/A/Headers/"
cat > "$FW/Versions/A/Resources/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>MediaRemoteAdapter</string>
<key>CFBundleIdentifier</key><string>io.opennotch.MediaRemoteAdapter</string>
<key>CFBundleName</key><string>MediaRemoteAdapter</string>
<key>CFBundlePackageType</key><string>FMWK</string>
<key>CFBundleShortVersionString</key><string>0.1</string>
<key>CFBundleVersion</key><string>0.1.0</string>
</dict></plist>
PLIST
ln -sfn A "$FW/Versions/Current"
ln -sfn Versions/Current/MediaRemoteAdapter "$FW/MediaRemoteAdapter"
ln -sfn Versions/Current/Headers "$FW/Headers"
ln -sfn Versions/Current/Resources "$FW/Resources"
codesign --force --sign - "$FW"
cp "$SRC/bin/mediaremote-adapter.pl" "$OUT/mediaremote-adapter.pl"
echo "Built $FW"
