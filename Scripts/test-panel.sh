#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc -swift-version 5 -D PANEL_TEST -parse-as-library Sources/*.swift Tests/PanelChecks.swift -o .build/panel-checks
.build/panel-checks
