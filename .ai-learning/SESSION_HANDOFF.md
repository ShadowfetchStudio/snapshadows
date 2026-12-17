# Session handoff

**[Round 13 · Build 17 recording and Recent](CRUCIBLE_2026-12-17_R13.md)** · A 30-minute moving-window and tone test saved 1,800.167 seconds at 1920 × 1080. All 900 sound transitions matched. Audio had zero timestamp gaps, overlaps or silent runs. Video averaged 28.61 fps at a 30 fps limit. The longest frame interval was 80 ms. The full file decoded and 51,500 packet and frame timestamps passed the ordering checks. One successful run cannot exclude intermittent freezes. The harness used its own window and tone. It did not test microphone input, other apps, steady 30 fps or recovery from a real capture service stall. Increasing audio bytes can hide a frozen picture. Physical menu clicks and spoken VoiceOver remain open.

**[Round 13 opening pass](CRUCIBLE_2026-12-17_R13.md)** · The baseline passed 99 XCTest cases. The new stalled-writer case then failed on the prior behavior. Build 17 passed all 101 cases. See the recording evidence below.

**Round 12 · 0.3.1 build 16** · [Review](CRUCIBLE_2026-12-17_R12.md). A recording with audio that macOS ends early now says so instead of looking like a normal save. Hiding the app or the recorded window no longer stops a silent recording. Silent 60 fps recording now averages 60 fps on a 100 Hz display instead of about 56. macOS still ends recordings under startup-disk pressure, and the app can now only warn. Audio recordings have no stall check or reconnect. Synchronization was measured over at most 374 s with one tone source. The microphone, other applications' sound, VoiceOver and physical menu clicks remain open.

**Round 11 · 0.3.1 build 15** · [Review](CRUCIBLE_2026-12-17_R11.md). Silent recording now checks for a stalled capture service and preserves usable footage when callbacks stop. The menu panel ignores stale mouse and keyboard events from an earlier opening. Recovery cannot reconstruct lost frames. Sources that omit idle notifications could trigger a false stop. Real display changes, microphone and system audio, VoiceOver and physical menu clicks remain open.

**Round 10 · 0.3.1 build 14** · [Review](CRUCIBLE_2026-12-17_R10.md). The gap warning now ignores a deliberate still pause. ScreenCaptureKit keeps reporting unchanged content while a window is still, and the silent recorder now counts those reports as proof that capture was running. A service stall without a disconnect can still lose motion, and nothing restarts the stream. A silent pause shorter than about one second between moving stretches is still reported. System audio, microphone capture, multiple physical screens, VoiceOver and real mouse interaction need further testing.

**Round 9 · 0.3.1 build 13** · [Review](CRUCIBLE_2026-12-17_R9.md). The menu uses a nonactivating panel with explicit outside-click and Escape handling. A failed silent reconnect stops at the last connection boundary instead of adding a frozen tail. A service stall without a disconnect can still lose motion. The warning can also flag intentional pauses. System audio, microphone capture, multiple physical screens, VoiceOver and real mouse interaction need further testing.

**Round 8 · 0.3.1 build 12** · [Review](CRUCIBLE_2026-12-17_R8.md). Silent recording now writes fragmented H.264 movies in the selected folder. The app preserves written frames after a timeout and can reconnect once to the same source after an interrupted connection. Long moving windows can still show multi-second freezes. Audio uses the original system recorder and still needs low-storage, mic and synchronization tests. Whole-display, picker, sleep and permission changes need dedicated trials.

**Round 7 · 0.3.1 build 11** · [Review](CRUCIBLE_2026-12-17_R7.md). Build 11 warns about low startup storage before recording. The long capture still stopped early after 1050.792 seconds. Long recording and intermittent menu visibility remain blocked. The advisory cannot prevent a system storage interruption.

**Round 6 popover follow-up** · In six fresh launches of an isolated build 10 test copy, the popover missed 19, 0, 0, 0, 0, 0 expected states respectively in sets of 40 presses. The probe checks window geometry 420 ms after each Accessibility press. A missed toggle can shift subsequent expectations. The count measures mismatched states, not independent defects. The cause is unresolved. The probe now prints the press number and the expected and observed states on each mismatch.

**Round 6 · 0.3.1 build 10** · [Review](CRUCIBLE_2026-12-17_R6.md). All 100 rapid recording cycles saved a movie. macOS stopped all three longer recordings early with a low-storage warning. Long capture remains blocked. macOS may interrupt recording even when the chosen destination has ample space.

**Round 5 · 0.3.1 build 10** · [Review](CRUCIBLE_2026-12-16_R5.md). The capture probe now checks the longest frame interval as well as the number of frames.

[Continuous review](LEARNING_LOOP.md) · Run `python3 -B .ai-learning/loop.py` for the current priorities, evidence and next experiments.

Removed the popover transition animation so rapid presses reliably reopen the controls. See [round 4](CRUCIBLE_2026-12-16_R4.md) for the staging checks and open risks.

**SnapShadows 0.3.1 build 10 · source candidate · December 16, 2026.** [Round 4 evidence](CRUCIBLE_2026-12-16_R4.md). Public distribution remains blocked. No change to existing release downloads.

Build scripts now stage the complete Mac app before replacing the previous output in one filesystem operation. A mismatched bundle identifier stops replacement.

**2026-12-15, Claude Code, cycle 1.** Audited the full source (3.8k lines), reproduced the 28-test baseline and the live capture probe, then:
- fixed recorder watchdogs to use the suspending clock so a stop at system sleep does not time out on wake;
- added a panel notice listing leftover `SnapShadows-<UUID>.partial.*` files from interrupted sessions, with Show in Finder (never deletes);
- added 2 tests (30 total), the `.ai-learning` directory, AGENTS.md/CLAUDE.md and CHANGELOG.md.

Next: see IMPROVEMENT_BACKLOG.md items 2–5. Do not claim production readiness until the open manual checks in docs/VERIFICATION.md are done.

**2026-12-15, Claude Code, release prep 0.1.1 (build 2).** Version bumped in project.yml and regenerated with XcodeGen; CHANGELOG Unreleased became 0.1.1; README gained a First launch section. `./scripts/test.sh`: 30 tests, 0 failures. Release build re-signed outside the repo with the Apple Development identity (team MJ53Q33F9P, hardened runtime, audio-input entitlement); universal x86_64+arm64. Not notarized: `spctl -a -vv` rejects it as expected. Local package only, nothing pushed or published. `dist/SnapShadows.app` is still the ad-hoc build from `build.sh`.

**2026-12-15, Claude Code, cycle 2 flagship (0.2.0, build 3).** Baseline 30 tests → 44 tests, all passing; Release 0 warnings and warnings are now errors. Added the floating quick-review card, after-capture choice (save / save + copy / clipboard only with later Save), PNG/JPEG/HEIC, file name patterns, recent captures (panel + File → Open Recent), Native resolution, 60 fps (queue depth 8), click highlighting, SF Symbol status item, permission onboarding card, full main menu, settings migration, size-based finalization watchdog, Quit-during-shutdown fix, `scripts/install.sh`, opt-in launch timing. Live probe re-run (incl. 60 s 1080p30 and 60 fps), see docs/VERIFICATION.md. Renders: TEST_RUNNER_SNAP_RENDER_DIR.

Next: IMPROVEMENT_BACKLOG items 1–3. The new UI flows have only been verified through tests and offscreen renders; do the hands-on pass before calling them done.

2026-12-15 cycle 3. 0.2.1 (4) built, signed and installed locally over 0.2.0. Rollback and preference export remain in ignored dist/rollback. Do not publish that directory. See docs/DESIGN_REVIEW.md and docs/VERIFICATION.md. Next check the system picker, audio sync and long recordings under load. Screen access was off during installed UI checks.

2026-12-15 · 0.2.2 build 5 candidate 012f67d. See PRODUCT_EXCELLENCE.md for three checks, measurements and gaps. No rollback copies retained. The 0.2.1 release does not include selection export.

## 0.2.3 (6) · 15 December 2026

Local candidate c5839c5. [Engineering report](../docs/ENGINEERING-0.2.3.md) and [workspace review](REVIEW-0.2.3.md). No public release or system install this cycle. Next reproduce the first-launch delta, then test fresh consent, window focus and actual paste on a clean account. Preserve recovery files and never assume a crop removes a previously copied original.

## First batch · 15 December 2026 · branch improve/first-batch (not merged, not pushed)

Worktree `scratch/fb-snapshadows` from main 0b7405e. Built the owner-approved first batch:
- **Capture on mouse release.** A finished screenshot region drag captures on mouse-up. Shift held at any time during the drag (latched in `SelectorCanvas.holdingAdjust`, also read at mouse-up) keeps today's adjust mode. Recording regions, move/resize drags, Space-centered selections and selections under 2 points never auto-capture. Rule: `SelectionRelease.decide` in Geometry.swift. Setting: `Preferences.Values.captureOnRelease` (default on, decoded with `decodeIfPresent`), Settings → General → Capture toggle, passed via `CaptureRequest.captureOnRelease` to `SelectionOverlay`.
- **CI.** `.github/workflows/ci.yml` runs `scripts/test.sh` and `scripts/build.sh` on `xcode-27` with Xcode 27.1. Not yet run on GitHub.

Tests: 56 baseline → 60 (3 decision tests in GeometryTests, 1 preference test). No version bump; CHANGELOG has an Unreleased entry.

Next: a hands-on pass of the overlay on a real screen (release captures, Shift keeps the outline, recordings still confirm, the setting off restores the old flow, multi-display and Retina), then the first CI run on GitHub after the owner pushes.

## Crucible · 16 December 2026 · branch crucible/2026-12-16 (not pushed)

Worktree `scratch/crucible/snapshadows` from main ccc4fcd. Full report: [CRUCIBLE_2026-12-16.md](CRUCIBLE_2026-12-16.md). Fixed with failing-before tests: the low-disk stop that never fired (cached free space, data loss), raw stop messages (revoked access, macOS storage stop -3822, system stop, ReplayKit -5822, a pulled-out save drive), the JPEG/HEIC wording, a drag kept after Escape in the region view, and test-host symbolication that stalled on a Removable Volumes prompt. 60 → 74 tests; TSan and ASan/UBSan clean, including live recordings under TSan.

New tools: `scripts/endurance-recording.sh` and `scripts/RecordingEndurance.swift` (`record`, `analyze`, `scan`, `churn`) record the harness's own hidden window through the app's coordinator, recorder and store with no permission prompt, and decode every frame.

Open: frame delivery drops after ~5 minutes without user input (harness window; check a visible one), macOS can end a recording for startup-disk storage (-3822), a pulled-out drive loses the recording in progress, a fill of the last 128 MiB within one check, the 400-file Recent limit, the test host reading the owner's preference domain. Next: the owner's Developer ID and notarization, then a hands-on pass (overlay, window picker, preview, audio, sleep, Retina).

## Release prep 0.3.0 (7) · 16 December 2026 · branch release/0.3.0 (not pushed)

Worktree `scratch/release/snapshadows` from main 6652912. Version set in project.yml and regenerated with XcodeGen. CHANGELOG 0.3.0 folds in Unreleased and the unpublished 0.2.3 (6) candidate; an empty Unreleased heading stays. README: current version, what's new, download and checksum steps, the Apple Development and not-notarized caveat, and the real build requirement (macOS 26 SDK; the app runs on macOS 15). Tests, Release build, package and clean launch: see docs/VERIFICATION.md. Nothing tagged, pushed or published; a coordinating session publishes. Make release ZIPs with `ditto -c -k --keepParent --norsrc --noextattr`: without the two flags the ZIP carries `._` provenance entries and the app fails `codesign --verify` after a plain `unzip`.

## Crucible Round 2 · 16 December 2026 · branch crucible/2026-12-16-r2 (not pushed)

Full report: [CRUCIBLE_2026-12-16_R2.md](CRUCIBLE_2026-12-16_R2.md) (R1 report preserved untouched). Score **77 → 84 / 100**, Readiness **CONDITIONAL**.
Fixed with 7 new regression tests (74 → 81 XCTest cases; Debug, TSan, and ASan/UBSan all 81/81 green):
- XCTest host isolated from `UserDefaults.standard` via `EphemeralPreferences` (closes R1 D10).
- Per-URL `FileOperationGate` serializing `save(_:)` and `trash(_:)` (closes R1 D11).
- Time-bounded Recent Captures scan past 400 unrelated files up to 5,000 / 150 ms (closes R1 D9).
- One-click **Recover** for playable `.partial.mov` files via `MovieInspector.inspectPlayable` + `MediaStore.recoverUnfinished` (`RENAME_EXCL`, never deletes corrupt files).
- Balanced `ProcessInfoActivity` idle-sleep assertion during active recordings.
- Symlink rejection in `MediaStore.validate` (`clipboardFolder`) and `MediaStore.adopt`, plus basename sanitization and bidi-override test.
- Single live shortcut bar in `MediaPreview`, `Space`-during-drag fix in `SelectorCanvas`, `autoreleasepool` + `kCGImageSourceShouldCache: false` in image verification/copy, live Reduce Motion popover refresh, and clearer VoiceOver labels.
Bounded 60 s 1080p60 live recording passed (3,372 frames, 56.15 fps, 0 gaps > 50 ms, flat 59.8 MB footprint, full FFmpeg decode). Release universal build + `--norsrc --noextattr` ZIP + SHA-256 + clean-home launch verified in scratch. Remaining gates: Developer ID + notarization, human screen/audio/VoiceOver pass, D7 visible-window check, and pushing for CI.
