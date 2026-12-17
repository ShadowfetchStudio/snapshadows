# Verification

[Round 13 · Build 17 recording and Recent](../.ai-learning/CRUCIBLE_2026-12-17_R13.md) · A 30-minute moving-window and tone test saved 1,800.167 seconds at 1920 × 1080. All 900 sound transitions matched. Audio had zero timestamp gaps, overlaps or silent runs. Video averaged 28.61 fps at a 30 fps limit. The longest frame interval was 80 ms. The full file decoded and 51,500 packet and frame timestamps passed the ordering checks. One successful run cannot exclude intermittent freezes. The harness used its own window and tone. It did not test microphone input, other apps, steady 30 fps or recovery from a real capture service stall. Increasing audio bytes can hide a frozen picture. Physical menu clicks and spoken VoiceOver remain open.

Use `MODE=audio FPS=30 SECONDS_TO_RECORD=1800 ./scripts/endurance-recording.sh` in a graphical test session. Use `./scripts/check-recent.sh /absolute/path/to/SnapShadows.app` with Accessibility access to test a separate, locally re-signed copy. The script uses a tagged copy of a repository image in a new test folder. It opens the file from Recent, closes the preview, renames the fixture and repeats five times. It leaves the test folder in place.

[Round 12](../.ai-learning/CRUCIBLE_2026-12-17_R12.md) · A recording with audio that macOS ends early now says so instead of looking like a normal save. Hiding the app or the recorded window no longer stops a silent recording. Silent 60 fps recording now averages 60 fps on a 100 Hz display instead of about 56. macOS still ends recordings under startup-disk pressure, and the app can now only warn. Audio recordings have no stall check or reconnect. Synchronization was measured over at most 374 s with one tone source. The microphone, other applications' sound, VoiceOver and physical menu clicks remain open.

[Round 11](../.ai-learning/CRUCIBLE_2026-12-17_R11.md) · Silent recording now checks for a stalled capture service and preserves usable footage when callbacks stop. The menu panel ignores stale mouse and keyboard events from an earlier opening. Recovery cannot reconstruct lost frames. Sources that omit idle notifications could trigger a false stop. Real display changes, microphone and system audio, VoiceOver and physical menu clicks remain open.

[Round 10](../.ai-learning/CRUCIBLE_2026-12-17_R10.md) · The gap warning now ignores a deliberate still pause. ScreenCaptureKit keeps reporting unchanged content while a window is still, and the silent recorder now counts those reports as proof that capture was running. A service stall without a disconnect can still lose motion, and nothing restarts the stream. A silent pause shorter than about one second between moving stretches is still reported. System audio, microphone capture, multiple physical screens, VoiceOver and real mouse interaction need further testing.

[Round 9](../.ai-learning/CRUCIBLE_2026-12-17_R9.md) · The menu uses a nonactivating panel with explicit outside-click and Escape handling. A failed silent reconnect stops at the last connection boundary instead of adding a frozen tail. A service stall without a disconnect can still lose motion. The warning can also flag intentional pauses. System audio, microphone capture, multiple physical screens, VoiceOver and real mouse interaction need further testing.

[Round 8](../.ai-learning/CRUCIBLE_2026-12-17_R8.md) · Silent recording now writes fragmented H.264 movies in the selected folder. The app preserves written frames after a timeout and can reconnect once to the same source after an interrupted connection. Long moving windows can still show multi-second freezes. Audio uses the original system recorder and still needs low-storage, mic and synchronization tests. Whole-display, picker, sleep and permission changes need dedicated trials.

[Round 7](../.ai-learning/CRUCIBLE_2026-12-17_R7.md) · Build 11 warns about low startup storage before recording. The long capture still stopped early after 1050.792 seconds. Long recording and intermittent menu visibility remain blocked. The advisory cannot prevent a system storage interruption.

**Round 6 popover follow-up** · In six fresh launches of an isolated build 10 test copy, the popover missed 19, 0, 0, 0, 0, 0 expected states respectively in sets of 40 presses. The probe checks window geometry 420 ms after each Accessibility press. A missed toggle can shift subsequent expectations. The count measures mismatched states, not independent defects. The cause is unresolved. The probe now prints the press number and the expected and observed states on each mismatch.

[Round 6](../.ai-learning/CRUCIBLE_2026-12-17_R6.md) · All 100 rapid recording cycles saved a movie. macOS stopped all three longer recordings early with a low-storage warning. Long capture remains blocked. macOS may interrupt recording even when the chosen destination has ample space.

[Round 5](../.ai-learning/CRUCIBLE_2026-12-16_R5.md) · The capture probe now checks the longest frame interval as well as the number of frames. A 30-minute moving test showed multi-second gaps. Recording continuity remains blocked.

## 0.2.1 build 4 · 2026-12-15

On Apple silicon with Xcode 27.1, the afb3c94 baseline passed 44 tests in 6.98 s. The candidate passed 46 tests in 8.06 s including 100 rapid folder changes, upgrade preferences, accessibility labels, and 39 PNG attachments. Direct PNG writes to this external volume blocked the test host. The test script now exports attachments after XCTest exits. A first refresh assertion compared absolute temporary paths. The passing test verifies the file and its parent folder instead.

Run the following from the project root.

```sh
TEST_RUNNER_SNAP_RENDER_DIR="$PWD/.build/Renders" ./scripts/test.sh
./scripts/build.sh
PROBE_LONG_SECONDS=60 ./scripts/check-capture.sh
```

Run scripts/verify-movies.sh with the generated MOV paths. Both runs produced a 1920 × 1080 PNG, a 300 × 188 verified crop and six silent movies. All 12 decoded with increasing timestamps. The first 60.013 s movie averaged 11.16 fps during concurrent work. The same probe repeated at 29.07 fps over 60.010 s. The cause of the first drop is unconfirmed. Repeat short runs measured 29.12 fps at 1080p, 29.04 at 720p, 29.28 at 480p and Native, and 53.84 at the 1080p60 setting. Frame rate is variable.

The universal Release package passed strict signature, ZIP checksum and extracted executable comparisons. Installed over 0.2.0 after backup and checked both modes, General and Shortcuts in the running app. Screen access remained ungranted. The probe exercises the shared media pipeline in a separate process. Live end-to-end recording from the installed app, audio sync, long sessions, VoiceOver, Intel and mixed-scale hardware remain unverified. Apple Development signed, without notarization. See the [interface review](DESIGN_REVIEW.md).

## Development run

The development machine ran macOS 27.2.1 on Apple silicon with Xcode 27.1, Swift 6.4 and the macOS 27.0 SDK. The project targets macOS 15.0. Two displays reported 1920 × 1080 points at 1× scale.

- Debug XCTest completed with 28 tests and zero failures. Tests cover pixel geometry, preset bounds, single-session transitions, cancellation, permission denial, keyboard binding conflicts, PNG round trips, private clipboard writes, filename collisions, disk thresholds, invalid movies, callback ordering and bundle metadata.
- Light and dark renders of both panel modes and all four settings sections were inspected. The interface test stores these as XCTest attachments. The README uses renders of the actual SwiftUI controls in their initial permission state.
- The Release build contains arm64 and x86_64 slices. Local code-signature verification passed. Only Apple silicon was exercised.
- The running app switched panel modes, opened settings, switched displays using Tab, and canceled active region selection and a ten-second countdown with Escape. The packaged app accepted ⌥⇧2, reported a 960 × 540 selection through accessibility, and reported 970 × 540 after an Option-Shift-Right resize. ⌥⇧0 canceled the session. The test destination remained empty after cancellation.
- Automation timed out when interacting with the macOS window picker. Cancel from the app panel returned it to idle. The separate window capture below exercises the media backend using a known window ID. One automated recording-selection interaction also timed out. The stop shortcut returned the app to its ready state.

## Live capture

Run `./scripts/check-capture.sh` in a logged-in graphical session. It builds a small, independent executable using the app’s coordinator, screenshot, recording, geometry and storage code. It injects a known test window in place of interactive selection and checks the phase order, duplicate starts, repeated stops, and return to idle. It uses its own moving test window with four colored markers. The optional region step uses a display filter that includes only that window. No system audio or microphone is enabled.

The test produced a 1920 × 1080 PNG and a 300 × 188 PNG from a selection beginning 12 points from the upper-left corner. The two edges of the yellow marker were checked at 52 points from the crop origin. This catches missed offsets, a flipped Y axis, or scaling the entire image into the selection.

| Preset | H.264 MOV dimensions | Duration | Nominal fps reported by AVFoundation | Bytes |
| --- | --- | ---: | ---: | ---: |
| 1080p | 1920 × 1080 | 5.030 s | 27.54 | 433,291 |
| 720p | 1280 × 720 | 3.017 s | 27.82 | 118,973 |
| 480p | 854 × 480 | 3.008 s | 26.45 | 77,256 |

The recording output reported support for MPEG-4 and QuickTime. These checks used QuickTime only. Each movie had one H.264 video stream and no audio. Across three short runs, all nine files had strictly increasing packet decode timestamps and decoded frame times. FFmpeg decoded them through the last frame while preserving the input time base. Long sessions still need measurement.

## Cycle 2 live capture (0.2.0, 2026-12-15)

Same machine and method. The probe window now animates every 12 ms so every frame slot has new content, and the probe records every resolution, 60 fps and (with `PROBE_LONG_SECONDS=60`) one minute at 1080p30. Frame counts are from `ffprobe -count_frames`.

| Run | Dimensions | Duration | Frames | Delivered fps | Nominal fps (AVFoundation) |
| --- | --- | ---: | ---: | ---: | ---: |
| 1080p @ 30 | 1920 × 1080 | 5.025 s | 147 | 29.3 | 29.11 |
| 720p @ 30 | 1280 × 720 | 3.008 s | 88 | 29.3 | 29.17 |
| 480p @ 30 | 854 × 480 | 3.010 s | 87 | 28.9 | 28.90 |
| Native @ 30 | 1920 × 1080 | 3.012 s | 88 | 29.2 | 29.07 |
| 1080p @ 60 | 1920 × 1080 | 5.015 s | 272 | 54.2 | 54.20 |
| 1080p @ 30, 1 min | 1920 × 1080 | 60.007 s | 1743 | 29.0 | 29.04 |

All six movies passed `verify-movies.sh` (strictly increasing timestamps, full decode). Screenshot 1920 × 1080 and the 300 × 188 region marker check passed. Queue depth A/B at 60 fps: depth 4 gave 44.2 and 42.6 fps; depth 8 gave 55.3 and 55.7 fps. At 30 fps both gave about 29 fps. Audio was not recorded.

## Repeatable commands

```sh
./scripts/test.sh
./scripts/build.sh
codesign --verify --deep --strict --verbose=2 dist/SnapShadows.app
./scripts/check-capture.sh
```

The capture script prints its run directory. With a recent FFmpeg and FFprobe installed, use the optional verification script with that directory. It checks increasing timestamps and decodes the full video stream. Using the source time base prevents the null output from rounding distinct variable-rate frame timestamps to the same tick.

```sh
./scripts/verify-movies.sh .build/Probe/Run-*/*.mov
```

## Open manual checks

Use a disposable test folder and non-sensitive content. Confirm the file and playback after each step.

- [ ] On a fresh Mac, deny and grant screen access. Check guidance, relaunch behavior, and microphone prompts with the microphone off and on.
- [ ] Choose a separate app through the macOS window picker. Check the entire screenshot and recording path, including cancellation by the system.
- [ ] Capture a full desktop and a selected area on actual Retina, mixed-scale, portrait, and negative-origin screens. Check overlay exclusion, a moved display, and stale region rejection.
- [ ] Verify shortcuts while another app is active, including conflicts with other utilities and non-US keyboard layouts.
- [ ] Use a known tone and clap marker with system audio, microphone and both. Listen to every input, check synchronization, and test disconnects.
- [ ] Repeat start and stop. Close the selected window, remove a monitor, sleep, and quit while recording. Check interruption notices and saved output.
- [ ] Test a low-space volume, a readonly folder, a detached external drive and a failed move. Preserve preexisting files and inspect partial output.
- [ ] Run two hours at 1080p, track memory and frame delivery, and check the beginning, middle and end of playback.
- [ ] Exercise VoiceOver, keyboard-only navigation, increased contrast, reduced transparency and reduced motion. Check installation on the deployment baseline and Intel hardware before making platform-wide claims.

- [ ] 0.2: check the floating preview on a real capture (appearance on macOS 26 Liquid Glass and macOS 15 material, Reduce Motion, hover pause, Escape), clipboard-only Save, Move to Trash, the File → Open Recent menu and the status item states.

The app does not offer pause, OCR, a history library, annotation or trimming.

## Local 0.2.3 candidate

See the [engineering report](ENGINEERING-0.2.3.md) and [workflow evidence](../.ai-learning/REVIEW-0.2.3.md).

## Round 13 recording checks

Use a scratch folder on a Mac with a logged-in GUI session. The default is silent. Audio mode generates a quiet tone and captures only this process, with its 1080p preset and no microphone. It ignores WIDTH and PRESET. Leave the system volume alone.

```sh
MODE=build ./scripts/endurance-recording.sh /path/to/scratch
SECONDS_TO_RECORD=12 FPS=30 WIDTH=1280 ./scripts/endurance-recording.sh /path/to/scratch
MODE=audio FPS=30 SECONDS_TO_RECORD=600 ./scripts/endurance-recording.sh /path/to/scratch
END_AT=16 MODE=audio FPS=30 SECONDS_TO_RECORD=35 ./scripts/endurance-recording.sh /path/to/scratch
```

The last command injects an early end. Require an interruption notice, a playable retained movie and a nonzero exit. A compile failure or missing movie is not a pass. Compare actual and requested durations. Inspect the analyzer output for timestamp gaps, drift and audio edges even when the script succeeds. A flat-counter warning is tested separately in RecordingCoordinatorTests. Never infer microphone coverage from these checks.

## Crucible 2026-12-16

[Full report](../.ai-learning/CRUCIBLE_2026-12-16.md). Automated coverage of the open checks above, without a person at the screen:

- Repeat start and stop: 180 real recordings stopped at five points of startup, all published (`RecordingEndurance churn`). Closed window, removed display, revoked access and low disk: through the coordinator with a scripted recorder (`RecordingCoordinatorTests`). Quit: `kill -9` mid-recording left a playable partial that the panel lists as unfinished. Sleep: not tested.
- Low-space volume: a 600 MB disk image. This found and verified the fix for a low-disk stop that never fired. Detached drive: the same image force-detached mid-recording; the recording stopped within 2 s and the partial stayed on the image (unplayable, listed as unfinished); the messages are now plain. Read-only folder and failed move: not retested this cycle.
- Long recording: 24 minutes at 1080p60 (stopped by macOS for startup-disk storage, saved), 60 minutes at 1080p60 (saved, 185,202 frames, full decode, memory flat) and 30 minutes at 4K; see the report for frame delivery. Two hours: not run.

Long runs, on a Mac with a logged-in session (no screen-recording permission needed, nothing is shown):

```sh
SECONDS_TO_RECORD=3600 PRESET=1080 FPS=60 nice -n 10 ./scripts/endurance-recording.sh /path/to/scratch
PRESET=native WIDTH=3840 SECONDS_TO_RECORD=1800 nice -n 10 ./scripts/endurance-recording.sh /path/to/scratch
```

## 0.3.0 build 7 · release check · 2026-12-16

Built from the 0.3.0 version commit (848b723; the commits after it change documents only) on Apple silicon, macOS 27.2.1, Xcode 27.1, with DerivedData and the install folder in scratch. Load average 5–14 from other work.

- `./scripts/test.sh`: 74 tests, 0 failures, 21.9 s.
- `./scripts/build.sh`, the CI Release step with warnings as errors: succeeded. The only diagnostic is Xcode's App Intents metadata note. Universal, ad hoc, hardened runtime.
- `INSTALL_DIR=<scratch folder> ./scripts/install.sh`: signed with Apple Development, team MJ53Q33F9P, hardened runtime, no secure timestamp. The only entitlement is `com.apple.security.device.audio-input`. `x86_64 arm64`, version 0.3.0 (7), `LSMinimumSystemVersion` 15.0. No absolute build paths in the binary, and it links only system libraries. `spctl -a -vv` rejects it (origin Apple Development), as expected without notarization.
- `SnapShadows-0.3.0.zip` was made with `ditto -c -k --keepParent --norsrc --noextattr SnapShadows.app`, so it holds no AppleDouble `._` entries. `shasum -a 256 -c SHA256SUMS` passed. After extracting with `ditto -x -k` and again with `unzip`, the signature verified and the bundle was byte-identical to the signed build. A ZIP made without the two flags carried `._` entries for the provenance attribute, and the app failed `codesign --verify` after a plain `unzip`.
- Clean launch: the extracted app was copied with the test bundle ID `studio.shadowfetch.snapshadows.release030`, re-signed ad hoc and started with `env -i HOME=<empty folder> CFFIXED_USER_HOME=<same folder> SNAPSHADOWS_LAUNCH_LOG=1`. The first run loop came at 365.6 ms (load 8.9). After 5 s it had used 0.12 s of CPU with a 23 MB footprint. It quit on SIGTERM. The home folder stayed empty, and the test preference domain was removed with `defaults delete`.
- Not checked in this pass: Gatekeeper on a clean Mac, Intel hardware and the on-screen flows. See the [Crucible report](../.ai-learning/CRUCIBLE_2026-12-16.md) for the open checks.
