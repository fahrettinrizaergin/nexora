#!/bin/bash
# Nexora'yı derleyip çalıştırır.
set -euo pipefail
cd "$(dirname "$0")/.."
CONFIGURATION="${1:-Debug}"
xcodebuild -project Nexora.xcodeproj -scheme Nexora -configuration "$CONFIGURATION" -destination 'platform=macOS' build > /dev/null
PRODUCTS_DIR=$(xcodebuild -project Nexora.xcodeproj -scheme Nexora -configuration "$CONFIGURATION" -destination 'platform=macOS' -showBuildSettings 2>/dev/null | awk -F' = ' '/ BUILT_PRODUCTS_DIR/ {print $2; exit}')
open "$PRODUCTS_DIR/Nexora.app"
