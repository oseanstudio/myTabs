#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
dist="$root/dist"
asset="myTabs-macOS-Universal.dmg"
stage="$(mktemp -d "${TMPDIR:-/tmp}/mytabs-release.XXXXXX")"
mount=""
cleanup() {
    if [[ -n "$mount" ]]; then
        hdiutil detach "$mount" || hdiutil detach -force "$mount" || return
    fi
    rm -rf -- "$stage"
}
trap cleanup EXIT
mkdir "$stage/image"

for arch in x86_64 arm64; do
    bash "$root/Scripts/build-app.sh" --arch "$arch" --disable-sandbox \
        -Xswiftc -module-cache-path -Xswiftc "$stage/module-cache-$arch"
    cp "$dist/myTabs.app/Contents/MacOS/TabHop" "$stage/myTabs-$arch"
done

app="$stage/image/myTabs.app"
ditto "$dist/myTabs.app" "$app"
lipo -create "$stage/myTabs-x86_64" "$stage/myTabs-arm64" -output "$app/Contents/MacOS/TabHop"
lipo "$app/Contents/MacOS/TabHop" -verify_arch x86_64 arm64
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"

ln -s /Applications "$stage/image/Applications"
hdiutil create -ov -format UDZO -volname myTabs -srcfolder "$stage/image" "$dist/$asset"
hdiutil verify "$dist/$asset"
mkdir "$stage/mount"
hdiutil attach -readonly -nobrowse -noautoopen -mountpoint "$stage/mount" "$dist/$asset"
mount="$stage/mount"
codesign --verify --deep --strict -R '=identifier = "local.tabhop.menubar"' "$mount/myTabs.app"
[[ "$("$mount/myTabs.app/Contents/MacOS/TabHop" --version)" == "${MYTABS_VERSION:-1.1.0}" ]]
[[ "$(readlink "$mount/Applications")" == /Applications ]]
hdiutil detach "$mount"
mount=""
(cd "$dist" && shasum -a 256 "$asset" > "$asset.sha256")
