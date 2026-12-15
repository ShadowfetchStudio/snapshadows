#!/bin/bash
# A visible, generated test pattern. Only the probe's own window can be captured.
# No desktop, system audio, microphone, clipboard or user windows are accessed.
set -euo pipefail
cd "$(dirname "$0")/.."
root="${1:-$PWD/.build/Probe}"
mkdir -p "$root"
root=$(cd "$root" && pwd)
run=$(mktemp -d "$root/Run-XXXXXX")
printf 'Test files will remain in %s\n' "$run"
xcrun swiftc -swift-version 6 -parse-as-library -target "$(uname -m)-apple-macosx15.0" \
  SnapShadows/App/PreferenceStore.swift SnapShadows/Core/Permissions/*.swift \
  SnapShadows/Core/Capture/*.swift SnapShadows/Core/Storage/*.swift \
  SnapShadows/Core/Recording/*.swift scripts/WindowProbe.swift -o "$run/WindowProbe"
"$run/WindowProbe" "$run"
