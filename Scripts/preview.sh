#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/QuotaBar.iconset Docs
swift Scripts/Icon.swift .build/QuotaBar.iconset
swiftc -swift-version 5 Sources/{Quota,CodexClient,Store,PanelView}.swift Tests/Render.swift -o .build/preview
.build/preview
