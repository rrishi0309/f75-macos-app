#!/bin/bash
# Run scripts/build.sh first. Packaging uses uv and dmgbuild on macOS.
set -euo pipefail
cd "$(dirname "$0")/.."
app="build/F75.app"
codesign --verify --strict "$app"
version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
base="F75-${version}-$(uname -m)"
stage=$(mktemp -d "$PWD/build/package.XXXXXX")
trap 'rm -rf "$stage"' EXIT
ditto --noextattr --noqtn --norsrc "$app" "$stage/F75.app"
cp LICENSE "$stage/.LICENSE"
swift scripts/InstallerArt.swift build/Installer.png
uvx dmgbuild@2.0.0 -s scripts/dmg.py -D "stage=$stage" "F75" "$stage/installer.dmg"
mv "$stage/installer.dmg" "build/$base.dmg"
hdiutil verify "build/$base.dmg"
mv "$stage/.LICENSE" "$stage/LICENSE"
(cd "$stage" && COPYFILE_DISABLE=1 zip -X -rq archive.zip F75.app LICENSE)
mv "$stage/archive.zip" "build/$base.zip"
(cd build && shasum -a 256 "$base.dmg" "$base.zip" > "$base-SHA256SUMS")
