#!/bin/bash
# Nexora'yı derler. Kullanım: scripts/build.sh [Debug|Release]
set -euo pipefail
cd "$(dirname "$0")/.."
CONFIGURATION="${1:-Debug}"
xcodebuild -project Nexora.xcodeproj -scheme Nexora -configuration "$CONFIGURATION" -destination 'platform=macOS' build
