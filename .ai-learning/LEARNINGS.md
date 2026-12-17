# Learnings

**Round 12 · 0.3.1 build 16** · [Review](CRUCIBLE_2026-12-17_R12.md). A recording with audio that macOS ends early now says so instead of looking like a normal save. Hiding the app or the recorded window no longer stops a silent recording. Silent 60 fps recording now averages 60 fps on a 100 Hz display instead of about 56.

**Round 11 · 0.3.1 build 15** · [Review](CRUCIBLE_2026-12-17_R11.md). Silent recording now checks for a stalled capture service and preserves usable footage when callbacks stop. The menu panel ignores stale mouse and keyboard events from an earlier opening.

**Round 10 · 0.3.1 build 14** · [Review](CRUCIBLE_2026-12-17_R10.md). The gap warning now ignores a deliberate still pause. ScreenCaptureKit keeps reporting unchanged content while a window is still, and the silent recorder now counts those reports as proof that capture was running.

**Round 9 · 0.3.1 build 13** · [Review](CRUCIBLE_2026-12-17_R9.md). The menu uses a nonactivating panel with explicit outside-click and Escape handling. A failed silent reconnect stops at the last connection boundary instead of adding a frozen tail.

**Round 8 · 0.3.1 build 12** · [Review](CRUCIBLE_2026-12-17_R8.md). Silent recording now writes fragmented H.264 movies in the selected folder. The app preserves written frames after a timeout and can reconnect once to the same source after an interrupted connection.

**Round 7 · 0.3.1 build 11** · [Review](CRUCIBLE_2026-12-17_R7.md). Build 11 warns about low startup storage before recording. The long capture still stopped early after 1050.792 seconds.

**Round 6 · 0.3.1 build 10** · [Review](CRUCIBLE_2026-12-17_R6.md). All 100 rapid recording cycles saved a movie. macOS stopped all three longer recordings early with a low-storage warning.

**Round 5 · 0.3.1 build 10** · [Review](CRUCIBLE_2026-12-16_R5.md). The capture probe now checks the longest frame interval as well as the number of frames.

[Continuous review](LEARNING_LOOP.md) · Run `python3 -B .ai-learning/loop.py` for the current priorities, evidence and next experiments.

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

## Crucible 2026-12-16

- **URL resource values are cached per URL object and only dropped when a run loop turns.** Actors and detached tasks never turn one, so `url.resourceValues(forKeys: [.volumeAvailableCapacityKey])` on the same folder URL returned the free space from the start of the recording forever. Call `removeAllCachedResourceValues()` (on a copy is enough; the cache is shared) before every read that must be live. `MediaStoreTests.testFreeSpaceIsReadFreshForTheSameFolderURL`.
- **SCRecordingOutput does not report ENOSPC.** On a full volume the file simply stops growing, `recordedDuration` keeps counting and no delegate error arrives until stop, when finalization fails with "Failed due to failure to process first sample buffer" and leaves a movie without its `moov` atom (unplayable). The app's own free-space stop (128 MiB) is the only protection, so it must work.
- **replayd finalizes the movie if the recording app dies.** After `kill -9` of the recording process mid-recording, replayd stopped the stream and wrote the index: the `.partial.mov` was playable (23.8 s, 1,271 frames) and passed `MovieInspector`.
- **macOS 27 replayd stops streams with `SCStreamErrorInsufficientStorage` (-3822) when CacheDelete purges the startup disk at high urgency,** even when the movie is written to another volume with hundreds of GB free (seen at 92 % startup-disk use with 11.6 GB of swap). Its `localizedDescription` is "Unknown stream error"; map the code yourself.
- **A window of your own process can be recorded without Screen Recording permission** through `SCShareableContent.currentProcess`. Offscreen windows fail (-3811); a window at `CGWindowLevelForKey(.desktopWindow) - 1` is composited, captured and invisible. Drive it with `NSView.displayLink` and stamp a frame number into each refresh to count delivered, repeated and skipped frames after decoding (`scripts/RecordingEndurance.swift`).
- **60 fps on a 100 Hz display delivers about 55 fps.** Frames exist only at 10 ms refresh boundaries; with a 16.7 ms minimum interval most frames land 20 ms apart and some 10 ms (p50 18.3 ms). That explains the long-standing "54–56 fps at 60" measurements.
- **XCTest symbolicates failures in process.** It opens object files in DerivedData; on an external volume that asked macOS for Removable Volumes access on behalf of the test host and the run hung at the 60 s allowance. `-XCTDisableAggressiveSymbolication YES` in the scheme's test arguments prevents it.
- **Layer-hosting views ignore `isGeometryFlipped` on the root layer.** Place sublayers in bottom-left coordinates.
- **ScreenCaptureKit slows a hidden window's frames after 5 minutes without user input.** Four of four measured stretches with keyboard/mouse idle time past 300 s (`CGEventSource.secondsSinceLastEventType(.combinedSessionState, …)`) dropped delivery from ~55 to 5–30 fps within 10 s, and the first input restored it; never below 300 s. Not GPU load, not App Nap, not display sleep (holding `PreventUserIdleDisplaySleep` did not help). Untested for visible content.
- **A disconnected save drive makes SCRecordingOutput fail with ReplayKit -5822** (`RPRecordingErrorFailedToProcessFirstSample`, "Failed due to failure to process first sample buffer"), the same code as a full disk. The free-space read on the vanished folder throws `NSFileReadNoSuchFileError`. The partial stays on the drive without a `moov` atom.
- **replayd logs a health line every 5 s per capture session** (`screenframeCount=` since the last line). `/usr/bin/log show --predicate 'process == "replayd" AND eventMessage CONTAINS "Health:"' --info` gives frames per minute without decoding the movie. In zsh call `/usr/bin/log`: plain `log` is a shell builtin.
- **An accessory app recording through ScreenCaptureKit was not App Napped** in 3 minutes without any activity assertion: 10 s timers stayed on time.
