# Project profile: SnapShadows

**Round 12 · 0.3.1 build 16** · [Review](CRUCIBLE_2026-12-17_R12.md). A recording with audio that macOS ends early now says so instead of looking like a normal save. Hiding the app or the recorded window no longer stops a silent recording. Silent 60 fps recording now averages 60 fps on a 100 Hz display instead of about 56.

**Round 11 · 0.3.1 build 15** · [Review](CRUCIBLE_2026-12-17_R11.md). Silent recording now checks for a stalled capture service and preserves usable footage when callbacks stop. The menu panel ignores stale mouse and keyboard events from an earlier opening.

**Round 10 · 0.3.1 build 14** · [Review](CRUCIBLE_2026-12-17_R10.md). The gap warning now ignores a deliberate still pause. ScreenCaptureKit keeps reporting unchanged content while a window is still, and the silent recorder now counts those reports as proof that capture was running.

**Round 9 · 0.3.1 build 13** · [Review](CRUCIBLE_2026-12-17_R9.md). The menu uses a nonactivating panel with explicit outside-click and Escape handling. A failed silent reconnect stops at the last connection boundary instead of adding a frozen tail.

**Round 8 · 0.3.1 build 12** · [Review](CRUCIBLE_2026-12-17_R8.md). Silent recording now writes fragmented H.264 movies in the selected folder. The app preserves written frames after a timeout and can reconnect once to the same source after an interrupted connection.

**Round 7 · 0.3.1 build 11** · [Review](CRUCIBLE_2026-12-17_R7.md). Build 11 warns about low startup storage before recording. The long capture still stopped early after 1050.792 seconds.

**Round 6 · 0.3.1 build 10** · [Review](CRUCIBLE_2026-12-17_R6.md). All 100 rapid recording cycles saved a movie. macOS stopped all three longer recordings early with a low-storage warning.

**Round 5 · 0.3.1 build 10** · [Review](CRUCIBLE_2026-12-16_R5.md). The capture probe now checks the longest frame interval as well as the number of frames.

Removed the popover transition animation so rapid presses reliably reopen the controls. See [round 4](CRUCIBLE_2026-12-16_R4.md) for the staging checks and open risks.

**SnapShadows 0.3.1 build 10 · source candidate · December 16, 2026.** [Round 4 evidence](CRUCIBLE_2026-12-16_R4.md). Public distribution remains blocked. No change to existing release downloads.

- **What it is:** menu-bar screenshot and screen-recording utility for macOS (region, window, display). PNG via `SCScreenshotManager`; H.264 MOV via `SCRecordingOutput`.
- **Platform:** macOS 15.0+, Swift 6 with complete strict concurrency, Xcode project generated from `project.yml` (XcodeGen). No third-party packages.
- **Status** · 0.3.1 build 10. Local verification used an ad hoc signature. No notarization. MIT license.
- **Entry points:** `SnapShadows/App/AppDelegate.swift` (lifecycle, alerts, quit handling), `Core/Capture/CaptureCoordinator.swift` (one capture at a time), `Core/Recording/RecordingSession.swift` (`DirectRecorder`).
- **Build/test:** `./scripts/test.sh` (XCTest, 81 tests), `./scripts/build.sh` (Release to `dist/`), `./scripts/install.sh` (signed install to `INSTALL_DIR`, default /Applications), `./scripts/check-capture.sh` (live capture against the probe's own window), `./scripts/verify-movies.sh` (FFmpeg timestamp/decode check).
- **Product focus:** screenshot accuracy, 1080p recording reliability, frame delivery, A/V sync, safe recording finalization.
- **Warnings:** `SWIFT_TREAT_WARNINGS_AS_ERRORS: YES` since 0.2.0.
