#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
derived="${SNAP_DERIVED_DATA:-$PWD/.build/DerivedData}"
# The test host can block on a removable-volume permission dialog. Let Xcode
# record attachments and export from this shell after XCTest finishes instead.
renders="${TEST_RUNNER_SNAP_RENDER_DIR:-}"
unset TEST_RUNNER_SNAP_RENDER_DIR
if [[ -n "$renders" ]]; then
    mkdir -p "$renders" "$derived"
    run=$(mktemp -d "$derived/Interface-XXXXXX")
    set -- "$@" -resultBundlePath "$run/Tests.xcresult"
fi
xcodebuild -project SnapShadows.xcodeproj -scheme SnapShadows \
    -configuration Debug -destination "platform=macOS,arch=$(uname -m)" \
    -derivedDataPath "$derived" -test-timeouts-enabled YES \
    -default-test-execution-time-allowance 60 test "$@"
if [[ -n "$renders" ]]; then
    xcrun xcresulttool export attachments --path "$run/Tests.xcresult" --output-path "$run/png"
    python3 - "$run/png" "$renders" <<'PY'
import json, pathlib, re, shutil, sys
source, destination = map(pathlib.Path, sys.argv[1:])
for test in json.loads((source / "manifest.json").read_text()):
    for attachment in test["attachments"]:
        name = attachment["suggestedHumanReadableName"].split("_")[0]
        file = pathlib.Path(attachment["exportedFileName"])
        if file.suffix == ".png" and re.fullmatch(r"[A-Za-z0-9-]+", name):
            shutil.copyfile(source / file.name, destination / (name + ".png"))
PY
fi
