# Learnings

- `Task.sleep(for:)` uses `ContinuousClock`, which keeps counting through system sleep. Watchdogs that should measure awake work time must pass `clock: .suspending`. (Cycle 1)
- `SCRecordingOutput` on this Mac produces nominal 25–29 fps for a 30 fps cap with a constantly animating source; frame delivery is variable-rate. Verify timestamps with `-fps_mode passthrough -enc_time_base demux` or the null muxer can collapse distinct timestamps.
- The live probe (`scripts/check-capture.sh`) needs a logged-in GUI session and screen-recording permission for the terminal host; it does not touch user windows or audio.
- `xcodebuild test` prints `com.apple.linkd.autoShortcut` connection errors in this environment; they are harmless noise, not test failures.
- Swift Testing is not used; XCTest only. Interface renders are stored as XCTest attachments.

## Cycle 2 (2026-12-15)

- `SCStreamConfiguration.queueDepth` matters at 60 fps: depth 4 delivered 43–44 fps, depth 8 delivered 55–56 fps (1080p, constantly animating window). At 30 fps depth 4 vs 5/8 made no measurable difference (~29 fps).
- The old probe animated every 32 ms (~31 Hz), which itself capped distinct frames near 30. Animate faster than the highest capture rate when measuring delivery.
- On macOS 26+, status items are not listed under the app's PID in `CGWindowListCopyWindowInfo`, so "first window" for a menu-bar app has to be measured inside the app (kernel process start time via `sysctl KERN_PROC_PID`, see `LaunchMetrics`).
- SwiftUI's accessibility tree is empty when walked in-process through `NSAccessibility` methods, but the AX API (`AXUIElementCreateApplication(getpid())`) from a detached task returns it without accessibility trust. Good enough for automated label checks.
- `NSView.cacheDisplay` cannot draw Liquid Glass (`glassEffect`) backgrounds or glass-styled controls, so renders of glass UI look broken. Render the material fallback for review (`prefersMaterialBackground` environment key).
- Synthesized `Decodable` ignores property default values: one new stored property makes old JSON fail to decode. With `try? decode ?? Values()` that silently resets every setting. Decode each key with `decodeIfPresent`.
- `URL` equality is literal: `/var/...` vs `/private/var/...` differ. Compare `lastPathComponent` or `standardizedFileURL`/`resolvingSymlinksInPath()` in tests.

## Reusable across ShadowCode apps

- Opt-in launch timing: an env var (`<APP>_LAUNCH_LOG=1`) that prints ms since kernel process start at `didFinishLaunching` and the first run-loop turn; launch the Release copy with a test bundle ID from a scratch folder so real preferences stay untouched. Median of 3 after one warm-up.
- Automated accessibility check via the AX API on the test host's own PID (see `InterfaceTests.testKeyControlsHaveAccessibilityLabels`).
- `TEST_RUNNER_<NAME>` env vars reach XCTest as `<NAME>`; use them to write render PNGs to a folder the owner can open.
- Settings structs: hand-written `Codable` with `decodeIfPresent` for every key, plus a test that decodes the previous version's JSON.
- A pure "decide" function for Quit (`TerminationPlan`) keeps `applicationShouldTerminate` testable; skip modal questions after `willPowerOffNotification`.
- Install script pattern: build → sign (team identity found by certificate OU, else ad hoc) → verify → copy to a hidden staging name in the same folder → rename old to `.previous` → rename staging into place → delete `.previous`; refuse when the destination's binary is running unless `--force`.
- Floating review card: `NSPanel` with `.nonactivatingPanel`, `becomesKeyOnlyIfNeeded`, hover pauses auto-dismiss, fade-only animation under Reduce Motion.

## First batch (2026-12-15)

- Mouse-up policy for the region overlay lives in a pure `SelectionRelease.decide`; the private AppKit canvas only reports the gesture (draw/move/resize) and whether Shift was seen. Latch modifiers across `mouseDown`, `mouseDragged` and `flagsChanged`: people often lift the modifier a moment before the button.
- After `accept()` closes the overlay from inside `mouseUp`, do not call `NSCursor.set()`; the crosshair would stick over the app underneath until the pointer moves.
- GitHub's `runner` context is not available in `jobs.<id>.env`, only in step-level `env`/`run`. Hosted Xcode images are labelled `xcode-NN` (e.g. `xcode-27`), separate from `macos-NN`.
