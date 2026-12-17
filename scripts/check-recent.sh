#!/bin/bash
# Run against a locally built app. Only the temporary copy gets a new identity.
set -euo pipefail
cd "$(dirname "$0")/.."
source_app="${1:-$PWD/dist/SnapShadows.app}"
test -x "$source_app/Contents/MacOS/SnapShadows" || { echo "Build SnapShadows first." >&2; exit 1; }
root="${2:-$PWD/.build/Recent}"
mkdir -p "$root"
root=$(cd "$root" && pwd)
run=$(mktemp -d "$root/Run-XXXXXX")
echo "Test copy and fixture remain in $run"
app="$run/SnapShadows.app"
mkdir "$run/home" "$run/tmp" "$run/Captures"
ditto "$source_app" "$app"
plutil -replace CFBundleIdentifier -string studio.shadowfetch.crucible.snapshadows.recent.test "$app/Contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --deep --strict "$app"
export HOME="$run/home" CFFIXED_USER_HOME="$run/home" TMPDIR="$run/tmp/"
swiftc scripts/check-popover.swift -o "$run/check-popover"
cp docs/images/popover-recording-dark-contrast.png "$run/Captures/First.png"
xattr -w studio.shadowfetch.snapshadows.capture 1 "$run/Captures/First.png"
# UserDefaults command-line overrides accept Data as a hex property list.
prefs=$(python3 -B -c 'from pathlib import Path
import json,sys
print("<"+json.dumps({"folder":Path(sys.argv[1]).as_uri()}).encode().hex()+">")' "$run/Captures")
"$app/Contents/MacOS/SnapShadows" -didShowWelcome YES -capturePreferences.v1 "$prefs" &
pid=$!
trap 'kill "$pid" 2>/dev/null || true; wait "$pid" 2>/dev/null || true' EXIT
sleep 4
"$run/check-popover" "$pid" --recent
