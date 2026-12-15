# Architecture (verified 2026-12-15 against commit 1d083fa + cycle 1)

- `AppDelegate` owns the accessory app, `StatusController` (NSStatusItem + NSPopover hosting SwiftUI `CapturePopover`), settings and preview windows.
- `AppModel` (@MainActor @Observable) holds `Preferences`, `Permissions`, `TargetSelector`, `Shortcuts`, `CaptureCoordinator`, and the list of unfinished staged files.
- `CaptureCoordinator` runs one `CaptureRequest` per UUID token through `CaptureLifecycle` (idle → preparing → selecting → countdown → saving | starting → recording → finalizing → idle). Late callbacks with a stale token are ignored.
- Dependencies are injected via protocols (`PermissionChecking`, `TargetSelecting`, `ScreenshotCapturing`, `MediaStoring`, `RecordingSession`), which is how the coordinator tests and the `WindowProbe` integration executable substitute targets.
- `DirectRecorder` wraps one `SCStream` + `SCRecordingOutput`. `RecordingGate` serializes stream-ready / output-ready / stop / complete. Watchdogs: 20 s for startup, 30 s for finalization, measured on the suspending clock.
- `MediaStore` (actor) validates folders, enforces `DiskPolicy` (256 MiB to start, stop below 128 MiB), writes PNGs, and publishes staged files with an exclusive `renamex_np(RENAME_EXCL)` move. Staged names: `SnapShadows-<UUID>.partial.<png|mov>`.
- `MovieInspector` checks playability, duration, dimensions, H.264, audio-track presence, and decodes one frame before a movie is published.
- Global hotkeys: Carbon `RegisterEventHotKey` plus a local NSEvent monitor; both resolve through the same conflict rules.

## Cycle 2 additions (verified 2026-12-15, 0.2.0)

- `CaptureRequest` now carries `afterCapture` (save / saveAndCopy / copyOnly), `preview` (floating / window / none), `format` (PNG/JPEG/HEIC) and `naming` (`FileNaming` pattern). `destination` is `MediaStore.clipboardFolder` (temp dir) for clipboard-only screenshots, the save folder otherwise.
- `MediaStoring.saveImage(_:in:format:naming:target:)` replaces `savePNG` in the protocol (`MediaStore.savePNG` remains for the probe). `MediaStore.adopt(_:into:)` copies a clipboard-only file into the folder through the same staged, exclusive-rename publish. `publish` tags every saved file with the `studio.shadowfetch.snapshadows.capture` xattr (`CaptureTag`).
- `MediaStore.recentCaptures(in:limit:)` lists tagged files or 0.1-named files, newest first, bounded to 400 attribute reads. `AppModel.scanUnfinished()` refreshes both `unfinished` and `recent` off the main actor.
- `QuickPreview` (Features/Preview/QuickPreview.swift): non-activating floating `NSPanel` hosting `QuickPreviewCard`, state in `QuickPreviewState`. `AppDelegate` implements the new `AppActions` (`save`, `trash`, `openRecent`).
- `Preferences.Values` and `RecordingOptions` have hand-written `Codable` with every key optional, plus migration of 0.1 `copyPNG`/`showPreview`.
- `TerminationPlan.decide` is the pure Quit policy; `AppDelegate` sets `poweringOff` from `NSWorkspace.willPowerOffNotification`.
- `DirectRecorder.finalizeTimeout(bytes:)` sizes the stop watchdog (30 s + 10 s/GiB, max 300 s). `FrameRate.queueDepth` = 5 at 30 fps, 8 at 60 fps.
- `StatusController.symbol(for:)` maps phases to SF Symbols; the custom "SP" template image was removed.
- Main menu is built in `AppDelegate.installMenu()`; Capture items mirror live shortcuts in `menuNeedsUpdate`.
