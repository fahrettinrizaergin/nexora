#!/bin/bash
# Birim ve bütünleşme testlerini çalıştırır.
set -euo pipefail
cd "$(dirname "$0")/.."
xcodebuild -project Nexora.xcodeproj -scheme Nexora -configuration Debug -destination 'platform=macOS' test
