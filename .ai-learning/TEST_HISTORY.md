# Test history

**[Round 13 · Build 17 recording and Recent](CRUCIBLE_2026-12-17_R13.md)** · A 30-minute moving-window and tone test saved 1,800.167 seconds at 1920 × 1080. All 900 sound transitions matched. Audio had zero timestamp gaps, overlaps or silent runs. Video averaged 28.61 fps at a 30 fps limit. The longest frame interval was 80 ms. The full file decoded and 51,500 packet and frame timestamps passed the ordering checks. At one minute the harness footprint was 61.2 MB. Minutes 2–30 ranged from 46.3 to 46.8 MB and ended at 46.5 MB. The harness used 48.09 CPU seconds. Finalization and initial verification took 199 ms. Video p95 interval was 40 ms. Mean audio offset was −29.5 ms, ranging from −61.7 to −3.3 ms. The drift estimate was +0.025 ms/min. The concurrent workloads differed from the ten-minute baseline, so the numbers do not isolate the cost of the progress warning.

**[Round 13 opening pass](CRUCIBLE_2026-12-17_R13.md)** · The baseline passed 99 XCTest cases. The new stalled-writer case then failed on the prior behavior. Build 17 passed all 101 cases. See the recording evidence below.

**Round 12 · 0.3.1 build 16** · [Review](CRUCIBLE_2026-12-17_R12.md). All 99 tests passed. Thread Sanitizer reported nothing across 28 recording and coordinator tests. Own-process audio runs saved 374.0 s and 165.8 s of 720 s and 660 s before macOS purged storage. Hidden-window trials saved 30.13 s and 30.07 s. Capture tests used only the test processes' own windows and sound, never the microphone.

**Round 11 · 0.3.1 build 15** · [Review](CRUCIBLE_2026-12-17_R11.md). All 94 tests passed. All 100 rapid stops produced decodable movies with no partials. Separate connection replacement, stalled replacement and Stop during replacement tests produced readable movies. The static and six motion presets passed. Capture tests used only generated windows, without microphone or system audio.

**Round 10 · 0.3.1 build 14** · [Review](CRUCIBLE_2026-12-17_R10.md). All 92 tests passed, including two stream-entry cadence tests and a pure cadence test for silence inside an idle pause. The new still-pause test failed on the unchanged code. The 19 recorder and coordinator tests passed under Thread Sanitizer with no reports. The Release build succeeded as build 14. A generated window with a 0.8-second still pause raised the gap warning in 6 of 6 unchanged-build trials and 0 of 6 fixed-build trials. Recording used generated test windows only, without audio.

**Round 9 · 0.3.1 build 13** · [Review](CRUCIBLE_2026-12-17_R9.md). All 89 tests passed, including panel geometry on a secondary screen, cadence classification and a writer cutoff regression. Before the final cutoff adjustment, 100 real starts and stops saved 100 decodable clips with zero partial files. The slowest Stop took 1,025 ms. Recording used generated test windows only, without audio.

**Round 8 · 0.3.1 build 12** · [Review](CRUCIBLE_2026-12-17_R8.md). The final XCTest suite passed 86 tests. All 14 recorder and coordinator tests also passed under Thread Sanitizer. Two separate 100-cycle rapid-stop runs each published 100 movies without leftover partials. In the second run all 2,802 frames decoded and the longest stop took 219 ms. The rapid-stop trials preceded the reconnect and timeout changes. A duplicate timestamp and repeated cleanup are covered in the final test suite. No microphone, system audio or other application content was recorded.

**Round 7 · 0.3.1 build 11** · [Review](CRUCIBLE_2026-12-17_R7.md). All 83 tests passed and the release build succeeded. The low-storage fixture rendered in light, dark and both high-contrast styles. Inspection of the light and dark high-contrast samples found the warning fully visible. Independent FFmpeg decode and packet timestamp checks passed for all six movies, covering 31,105 packets. Partial duration still fails the long test.

**Round 6 popover follow-up** · In six fresh launches of an isolated build 10 test copy, the popover missed 19, 0, 0, 0, 0, 0 expected states respectively in sets of 40 presses. The probe checks window geometry 420 ms after each Accessibility press. A missed toggle can shift subsequent expectations. The count measures mismatched states, not independent defects. The cause is unresolved. The probe now prints the press number and the expected and observed states on each mismatch.

**Round 6 · 0.3.1 build 10** · [Review](CRUCIBLE_2026-12-17_R6.md). All 82 tests passed. Independent checks decoded all 118 generated movies. Default FFmpeg output timing initially produced duplicate timestamp warnings. Passing through the input time base removed those warnings. Packet checks found strictly increasing decode timestamps and unique presentation timestamps in every file. The short clips and incomplete runs do not clear the earlier 4.185-second gap.

**Round 5 · 0.3.1 build 10** · [Review](CRUCIBLE_2026-12-16_R5.md). The capture probe now checks the longest frame interval as well as the number of frames.

Removed the popover transition animation so rapid presses reliably reopen the controls. See [round 4](CRUCIBLE_2026-12-16_R4.md) for the staging checks and open risks.

**SnapShadows 0.3.1 build 10 · source candidate · December 16, 2026.** [Round 4 evidence](CRUCIBLE_2026-12-16_R4.md). Public distribution remains blocked. No change to existing release downloads.

Run `swift scripts/promote.swift --test` to repeat publication checks. The 1,000-swap trial and rejection cases passed.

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

## Crucible 2026-12-16 (branch crucible/2026-12-16)

Shared machine, load average 17–43 throughout. [Report](CRUCIBLE_2026-12-16.md).

| Commit | Suite | Result |
| --- | --- | --- |
| ccc4fcd baseline | scripts/test.sh | 60 passed, 0 failed, 10.68 s (load 37–43) |
| ccc4fcd baseline | scripts/build.sh | succeeded, 0 Swift warnings |
| f636e8b | scripts/test.sh | 72 passed, 0 failed, 20.15 s (load 31) |
| f636e8b | InterfaceTests with TEST_RUNNER_SNAP_RENDER_DIR | 4 passed, 43 renders |
| f636e8b | scripts/build.sh (scratch DerivedData) | succeeded, only the App Intents metadata note |
| 7629952 | deliberately failing test | reported in 15 s, no Removable Volumes prompt (hung to 60 s before) |
| de7377d | MediaStoreTests | 8 passed; the new fresh-free-space test failed before the fix (drop 0 after writing 128 MiB) |
| f636e8b | Coordinator + RecordingCoordinator tests | 7 passed |
| 3528e70 | SelectionOverlayTests | 7 passed; the Escape-during-drag test failed before |
| harness | 20 s 1080p60 smoke | 1,127 frames, 55.75 fps, 0 unreadable |
| harness | "30 min" 1080p60 | stopped by macOS (-3822) at 24 min 16 s; 48,314 frames, 0 unreadable, FFmpeg decode ok |
| harness | churn 30 + 150 cycles | 180/180 published, 0 partials, stop→published p95 97 ms |
| harness | kill -9 at 25 s | partial playable (1,271 frames), listed unfinished, SHA-256 unchanged |
| harness | disk full, before de7377d | stop never fired; 100.7 MB partial without moov |
| harness | disk full, after de7377d | stopped within 1 s, 15.4 s movie saved; abrupt fill also saved |
| f636e8b | install.sh into scratch INSTALL_DIR | Apple Development signature, hardened runtime, universal; ZIP SHA-256 verified |
| f636e8b | scripts/test.sh -enableThreadSanitizer YES | 72 passed, 0 runtime issues |
| f636e8b | scripts/test.sh -enableAddressSanitizer YES -enableUndefinedBehaviorSanitizer YES | 72 passed, 0 runtime issues |
| f636e8b | harness built with -sanitize=thread: churn 25 + 60 s 720p60 | 25/25 published, 55.8 fps, 0 TSan reports |
| f636e8b | huge images 6016 × 3384, 7680 × 4320, 16384 × 8640 (PNG/JPEG/HEIC, copy, thumbnail) | 9/9 saved, no partials, peak footprint 2.6 GB |
| harness | 60 min 1080p60 | 3,605 s saved, 185,202 frames, 0 unreadable, full FFmpeg decode, footprint 44.9–45.5 MB; 3 slow minutes after 5 min of user idle |
| harness | save drive force-detached mid-recording (DT1) | stopped within 2 s; partial kept on the drive, unplayable; raw messages (fixed in 74e8973) |
| 74e8973 | MediaStoreTests + RecordingCoordinatorTests | 14 passed; the 3 new assertions failed before the fix |
| 74e8973 | scripts/test.sh | 74 passed, 0 failed, 0 compiler warnings (load 6–9) |
| 74e8973 | install.sh into scratch INSTALL_DIR, ZIP, re-extract, clean launch with fresh HOME | Apple Development signature valid, hardened runtime, universal; SHA-256 73cf463b…; launch 329 ms, 16 MB |
| harness | 30 min 4K60 (3840 × 2160 window) | 1,804.9 s saved, 82,895 frames, 0 unreadable, full FFmpeg decode; 53–56 fps while the user was active |
| harness variant | accessory app without activity assertion, 3 min 720p30 | no App Nap: 10.0 s timer spacing, 100 Hz rendering |
| harness variant | display- and system-sleep assertions held, 25 min 720p30 | still slowed in minutes 12–15 while idle was 307–538 s; saved, 0 unreadable |

## Release 0.3.0 (7) (branch release/0.3.0)

| Commit | Suite | Result |
| --- | --- | --- |
| 848b723 | scripts/test.sh (heavy.lock, scratch DerivedData) | 74 passed, 0 failed, 21.9 s (load 10) |
| 848b723 | scripts/build.sh (Release, warnings are errors) | succeeded, only the App Intents metadata note; x86_64 + arm64 compiled |
| 848b723 | install.sh into scratch INSTALL_DIR, ZIP, re-extract with ditto and unzip | Apple Development (MJ53Q33F9P), hardened runtime, universal, 0.3.0 (7); ZIP SHA-256 02ce356d…; bundle identical after both extractions |
| 848b723 | clean launch, test bundle ID, empty HOME and CFFIXED_USER_HOME (perf.lock) | first run loop 365.6 ms (load 8.9), 0.12 s CPU and 23 MB at 5 s; home stayed empty; test domain deleted |
