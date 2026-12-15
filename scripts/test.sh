#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
derived="${SNAP_DERIVED_DATA:-$PWD/.build/DerivedData}"
xcodebuild -project SnapShadows.xcodeproj -scheme SnapShadows \
    -configuration Debug -destination "platform=macOS,arch=$(uname -m)" \
    -derivedDataPath "$derived" -test-timeouts-enabled YES \
    -default-test-execution-time-allowance 60 test "$@"
