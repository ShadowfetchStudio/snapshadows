# Verification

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

The app does not offer 60 fps, pause, crash recovery, OCR, a history library, annotation or trimming.
