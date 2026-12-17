#!/bin/bash
# Long recording through the app's capture, recording and storage code, then a full decode.
# Records only this harness's own content, hidden below the desktop picture.
# MODE=audio plays and records only this process's quiet tone at 1080p. No microphone.
# MODE=build compiles without starting capture.
# Needs a logged-in GUI session; no screen-recording permission or prompt is involved.
#
#   scripts/endurance-recording.sh [output-folder]
#   PRESET=1080|720|480|native  FPS=30|60  SECONDS_TO_RECORD=1800  WIDTH=1920 (window width in points)
#
# Examples: 30 min at 1080p60 (default), or 4K with PRESET=native WIDTH=3840.
# Run it at low priority (nice -n 10) on a shared machine. Output movies are never deleted.
set -euo pipefail
cd "$(dirname "$0")/.."
root="${1:-$PWD/.build/Endurance}"
mkdir -p "$root"
root=$(cd "$root" && pwd)
preset="${PRESET:-1080}"
fps="${FPS:-60}"
duration="${SECONDS_TO_RECORD:-1800}"
width="${WIDTH:-1920}"
mode="${MODE:-silent}"
case "$mode" in
    silent|audio|build) ;;
    *) echo "Choose MODE=silent, audio or build." >&2; exit 2 ;;
esac
run=$(mktemp -d "$root/Run-XXXXXX")
log="$run/endurance.log"
printf 'Movies and log will remain in %s\n' "$run"
xcrun swiftc -O -swift-version 6 -parse-as-library -target "$(uname -m)-apple-macosx15.0" \
  SnapShadows/App/PreferenceStore.swift SnapShadows/Core/Permissions/*.swift \
  SnapShadows/Core/Capture/*.swift SnapShadows/Core/Storage/*.swift \
  SnapShadows/Core/Recording/*.swift scripts/RecordingEndurance.swift scripts/AudioSync.swift \
  -o "$run/RecordingEndurance"
[[ "$mode" != build ]] || exit 0
{ uptime; sw_vers -productVersion; } | tee "$log"
if [[ "$mode" == audio ]]; then
    "$run/RecordingEndurance" audio "$run" "$fps" "$duration" | tee -a "$log"
else
    "$run/RecordingEndurance" record "$run" "$preset" "$fps" "$duration" "$width" | tee -a "$log"
fi
movie=$(sed -n 's/^RESULT file=\(.*\) pixels=.*/\1/p' "$log")
[[ -f "$movie" ]] || { echo "No movie was published." >&2; exit 1; }
if [[ "$mode" == audio ]]; then
    "$run/RecordingEndurance" analyze-audio "$movie" | tee -a "$log"
else
    PATTERN_WINDOW_WIDTH="$width" "$run/RecordingEndurance" analyze "$movie" | tee -a "$log"
fi
if command -v ffprobe >/dev/null && command -v ffmpeg >/dev/null; then
    scripts/verify-movies.sh "$movie" | tee -a "$log"
fi
if grep -q '^INTERRUPTION ' "$log"; then
    echo "Capture reported an interruption. Review the retained movie and log." >&2
    exit 1
fi
