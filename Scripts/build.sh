#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export MACOSX_DEPLOYMENT_TARGET=13.0
app="dist/QuotaBar.app"
mkdir -p .build/QuotaBar.iconset "$app/Contents/MacOS" "$app/Contents/Resources"
swift Scripts/Icon.swift .build/QuotaBar.iconset
iconutil -c icns .build/QuotaBar.iconset -o "$app/Contents/Resources/QuotaBar.icns"
cp Resources/Info.plist "$app/Contents/Info.plist"
plutil -lint "$app/Contents/Info.plist"
slices=()
for arch in ${ARCHS:-arm64 x86_64}; do
    echo "Building $arch"
    swiftc -O -swift-version 5 -whole-module-optimization -parse-as-library -target "$arch-apple-macosx13.0" \
        -module-name QuotaBar Sources/*.swift -o ".build/QuotaBar-$arch"
    slices+=(".build/QuotaBar-$arch")
done
lipo -create "${slices[@]}" -output "$app/Contents/MacOS/QuotaBar"
strip -x "$app/Contents/MacOS/QuotaBar"
codesign --force --sign - --identifier app.quotabar.mac "$app"
codesign --verify --strict --verbose=1 "$app"
echo "$PWD/$app"
