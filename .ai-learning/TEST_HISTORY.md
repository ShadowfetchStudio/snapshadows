# Test history

| Date | Commit/cycle | Suite | Result |
| --- | --- | --- | --- |
| 2026-12-15 | 1d083fa baseline | XCTest (Debug) | 28 passed, 0 failed, 0 Swift warnings |
| 2026-12-15 | baseline | check-capture.sh live probe | PNG 1920×1080, region 300×188 marker verified, 3 MOVs valid |
| 2026-12-15 | baseline | verify-movies.sh (FFmpeg) | 3/3 monotonic DTS + frame timestamps, full decode |
| 2026-12-15 | cycle 1 | XCTest (Debug) | 30 passed, 0 failed |
| 2026-12-15 | cycle 1 | Release build + codesign --verify | passed, 0 Swift warnings |
| 2026-12-15 | cycle 1 | live probe + FFmpeg | passed, 3/3 movies decoded |

Not executed: sleep/wake during recording (needed to confirm the watchdog clock fix in practice), UI test of the unfinished-capture notice in the running app, VoiceOver, long-duration, audio.
