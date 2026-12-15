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
| 2026-12-15 | cycle 2 baseline (7e655ae) | XCTest (Debug) | 30 passed, 0 failed, 0 Swift warnings |
| 2026-12-15 | cycle 2 baseline | Release build | succeeded, 0 compiler warnings |
| 2026-12-15 | cycle 2 baseline | check-capture.sh + verify-movies.sh | PNG 1920×1080, region 300×188 verified, 3 MOVs valid, monotonic timestamps, full decode |
| 2026-12-15 | cycle 2 | queue depth A/B (live probe ×4) | depth 4: 60 fps → 44.2/42.6; depth 8: 55.3/55.7; 30 fps ≈29 either way |
| 2026-12-15 | cycle 2 (5bade57) | XCTest (Debug) | 44 passed, 0 failed, 0 Swift warnings (warnings are errors) |
| 2026-12-15 | cycle 2 | Release build | succeeded, 0 compiler warnings |
| 2026-12-15 | cycle 2 | check-capture.sh + PROBE_LONG_SECONDS=60 | PNG + region marker passed; 6 MOVs (1080p/720p/480p/Native @30, 1080p@60, 60 s 1080p@30) valid; verify-movies 6/6 |
| 2026-12-15 | cycle 2 | install.sh with INSTALL_DIR in scratch | fresh install, re-install swap (no `.previous` left), refusal while a process runs from the path, `--force`; signed Apple Development, team MJ53Q33F9P, hardened runtime |

Not executed in cycle 2: any click-through of the running app UI (floating preview, menus, settings), permission denial on a fresh account, audio, sleep/wake, long (>1 min) recording, Retina hardware.

2026-12-15 cycle 3. Baseline 44 passed. Candidate 46 passed, 39 renders. Both probe runs fully decoded. See docs/VERIFICATION.md for timing, the low frame-rate run and limitations.

2026-12-15 · 012f67d. 49 XCTest cases passed, 43 renders, five silent movie decodes and a two-session synthetic selection check. See PRODUCT_EXCELLENCE.md for limitations.

## 0.2.3 (6)

49 baseline tests passed, then 56 candidate tests passed. Six generated-window movies decoded. Compared a live 107 × 77 export pixel by pixel. Verified isolated installation, upgrade and signed ZIP extraction. [Details and limits](../docs/ENGINEERING-0.2.3.md).

## First batch (improve/first-batch)

| Date | Commit | Suite | Result |
| --- | --- | --- | --- |
| 2026-12-15 | 0b7405e baseline | scripts/test.sh (XCTest Debug) | 56 passed, 0 failed |
| 2026-12-15 | 2500619 | scripts/test.sh | 60 passed, 0 failed, 0 compiler warnings |
| 2026-12-15 | a08b7b5 | scripts/build.sh (Release, warnings are errors) | succeeded, codesign --verify passed, 0 compiler warnings |
| 2026-12-15 | a08b7b5 + docs | scripts/test.sh (second run) | 60 passed, 0 failed, 0 compiler warnings |

Not executed: the region overlay by hand (no GUI interaction with the owner's screen), check-capture.sh, the CI workflow on GitHub.
