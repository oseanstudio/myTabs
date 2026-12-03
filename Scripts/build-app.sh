#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="myTabs"
APP_VERSION="${MYTABS_VERSION:-1.1.0}"
APP_BUILD_NUMBER="${MYTABS_BUILD_NUMBER:-1}"
DIST_DIR="$ROOT_DIR/dist"
FINAL_APP="$DIST_DIR/${APP_NAME}.app"

if [[ ! "$APP_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ || ! "$APP_BUILD_NUMBER" =~ ^[0-9]+$ ]]; then
    echo "Expected a numeric MAJOR.MINOR.PATCH version and a numeric build number." >&2
    exit 1
fi

cd "$ROOT_DIR"
swift build -c release "$@"
BUILD_DIR="$(swift build -c release "$@" --show-bin-path)"

mkdir -p "$DIST_DIR"
STAGE_DIR="$(mktemp -d "$DIST_DIR/.mytabs-build.XXXXXX")"
cleanup() {
    if [[ -e "$STAGE_DIR/previous.app" && ! -e "$FINAL_APP" ]]; then
        if ! mv "$STAGE_DIR/previous.app" "$FINAL_APP"; then
            echo "Previous app is at $STAGE_DIR/previous.app" >&2
            return
        fi
    fi
    rm -rf -- "$STAGE_DIR"
}
trap cleanup EXIT
APP_BUNDLE="$STAGE_DIR/${APP_NAME}.app"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

cp "$BUILD_DIR/TabHop" "$APP_BUNDLE/Contents/MacOS/TabHop"
chmod +x "$APP_BUNDLE/Contents/MacOS/TabHop"
if [[ -f "$ROOT_DIR/LICENSE" ]]; then cp "$ROOT_DIR/LICENSE" "$APP_BUNDLE/Contents/Resources/LICENSE"; fi

cat > "$APP_BUNDLE/Contents/Info.plist" << PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>TabHop</string>
    <key>CFBundleIdentifier</key>
    <string>local.tabhop.menubar</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>myTabs</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>$APP_VERSION</string>
    <key>CFBundleVersion</key>
    <string>$APP_BUILD_NUMBER</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
PLIST

codesign --force --deep --sign - "$APP_BUNDLE"
codesign --verify --deep --strict "$APP_BUNDLE"

if [[ -e "$FINAL_APP" ]]; then
    mv "$FINAL_APP" "$STAGE_DIR/previous.app"
fi
mv "$APP_BUNDLE" "$FINAL_APP"

echo "Built $FINAL_APP"
echo "Run with: open \"$FINAL_APP\""
