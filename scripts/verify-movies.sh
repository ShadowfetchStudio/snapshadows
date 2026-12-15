#!/bin/bash
# Optional independent check for the short H.264 test movies. Requires recent FFmpeg.
set -euo pipefail
if [[ $# -eq 0 ]]; then
    echo "Usage: scripts/verify-movies.sh path/to/Run-*/*.mov" >&2
    exit 2
fi
for tool in ffmpeg ffprobe; do
    command -v "$tool" >/dev/null || { echo "$tool is required for independent verification." >&2; exit 1; }
done

check_movie_timestamps() {
    local movie="$1" kind="$2"
    ffprobe -v error -select_streams v:0 -show_entries "$kind" -of csv=p=0 "$movie" |
        awk -F, -v kind="$kind" '
            NF && $1 ~ /^-?[0-9]+$/ {
                if (count > 0 && $1 <= previous) {
                    printf "%s went from %s to %s at sample %d\n", kind, previous, $1, count + 1 > "/dev/stderr"
                    invalid = 1
                }
                previous = $1
                count++
            }
            $1 == "N/A" { invalid = 1 }
            END {
                if (invalid || count < 2) exit 1
                printf "  %s verified for %d samples\n", kind, count
            }'
}

for movie in "$@"; do
    printf '%s\n' "$movie"
    check_movie_timestamps "$movie" packet=dts
    check_movie_timestamps "$movie" frame=best_effort_timestamp
    # Preserve the variable frame times. A coarse fixed output time base can
    # quantize two distinct input timestamps to the same tick in the null muxer.
    ffmpeg -nostdin -v error -xerror -i "$movie" -map 0:v:0 \
        -fps_mode passthrough -enc_time_base demux -f null -
    printf '  Decoded the full video stream.\n'
done
