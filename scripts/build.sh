#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release
app="build/F75.app"
icons="build/AppIcon.iconset"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$icons"
cp assets/Info.plist "$app/Contents/"
cp "$(swift build -c release --show-bin-path)/F75" "$app/Contents/MacOS/"
sips -s format png assets/icon.svg --out build/icon.png >/dev/null
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" build/icon.png --out "$icons/icon_${size}x${size}.png" >/dev/null
    sips -z "$((size*2))" "$((size*2))" build/icon.png --out "$icons/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$icons" -o "$app/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo "Built $app"
