#!/bin/bash
# Local development build only. No account, installer or network access is needed.
set -euo pipefail
cd "$(dirname "$0")/.."
derived="${SNAP_DERIVED_DATA:-$PWD/.build/DerivedData}"
xcodebuild -project SnapShadows.xcodeproj -scheme SnapShadows \
    -configuration Release -destination 'generic/platform=macOS' \
    -derivedDataPath "$derived" build
product="$derived/Build/Products/Release/SnapShadows.app"
codesign --verify --deep --strict "$product"
mkdir -p dist
stage="$(mktemp -d dist/.build-app.XXXXXXXX)"
trap 'rm -rf "$stage"' EXIT
ditto "$product" "$stage/SnapShadows.app"
codesign --verify --deep --strict "$stage/SnapShadows.app"
swift scripts/promote.swift "$stage/SnapShadows.app" dist/SnapShadows.app
codesign --verify --deep --strict dist/SnapShadows.app
printf '\nBuilt %s/dist/SnapShadows.app\n' "$PWD"
