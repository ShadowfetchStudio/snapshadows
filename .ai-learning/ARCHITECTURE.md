# Architecture (verified 2026-12-15 against commit 1d083fa + cycle 1)

- `AppDelegate` owns the accessory app, `StatusController` (NSStatusItem + NSPopover hosting SwiftUI `CapturePopover`), settings and preview windows.
- `AppModel` (@MainActor @Observable) holds `Preferences`, `Permissions`, `TargetSelector`, `Shortcuts`, `CaptureCoordinator`, and the list of unfinished staged files.
- `CaptureCoordinator` runs one `CaptureRequest` per UUID token through `CaptureLifecycle` (idle → preparing → selecting → countdown → saving | starting → recording → finalizing → idle). Late callbacks with a stale token are ignored.
- Dependencies are injected via protocols (`PermissionChecking`, `TargetSelecting`, `ScreenshotCapturing`, `MediaStoring`, `RecordingSession`), which is how the coordinator tests and the `WindowProbe` integration executable substitute targets.
- `DirectRecorder` wraps one `SCStream` + `SCRecordingOutput`. `RecordingGate` serializes stream-ready / output-ready / stop / complete. Watchdogs: 20 s for startup, 30 s for finalization, measured on the suspending clock.
- `MediaStore` (actor) validates folders, enforces `DiskPolicy` (256 MiB to start, stop below 128 MiB), writes PNGs, and publishes staged files with an exclusive `renamex_np(RENAME_EXCL)` move. Staged names: `SnapShadows-<UUID>.partial.<png|mov>`.
- `MovieInspector` checks playability, duration, dimensions, H.264, audio-track presence, and decodes one frame before a movie is published.
- Global hotkeys: Carbon `RegisterEventHotKey` plus a local NSEvent monitor; both resolve through the same conflict rules.
