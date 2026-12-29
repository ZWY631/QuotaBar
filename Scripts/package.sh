#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
bash Scripts/test.sh
ARCHS="arm64 x86_64" bash Scripts/build.sh
cd dist
for arch in arm64 x86_64; do
    lipo QuotaBar.app/Contents/MacOS/QuotaBar -verify_arch "$arch"
done
ditto -c -k --norsrc --noextattr --noqtn --keepParent QuotaBar.app QuotaBar-macOS.zip
shasum -a 256 QuotaBar-macOS.zip > SHA256SUMS.txt
unzip -tq QuotaBar-macOS.zip
cat SHA256SUMS.txt
