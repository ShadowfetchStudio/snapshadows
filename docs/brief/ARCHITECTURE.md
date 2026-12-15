# Technical architecture

## Platform and tools
Proposed minimum macOS 15; use current installed stable Xcode/Swift toolchain. Verify exact SDK availability before writing APIs. Prefer Swift concurrency, protocol-based services, dependency injection, value configurations, actor-isolated mutable session state, and main-actor UI. Avoid unnecessary third-party dependencies.

| Framework | Role |
|---|---|
| SwiftUI | Settings, history, editors, UI state |
| AppKit | Status item, NSPanel, selection overlay, window lifecycle |
| ScreenCaptureKit | Screenshot/video capture, window/display filtering, audio, picker |
| AVFoundation / AVKit | Writer if needed, audio/video playback, trimming/export |
| VideoToolbox | Advanced encoding only if required |
| Core Media / Core Video | Sample buffers, media timestamps, pixel buffers |
| Core Graphics / Core Image | Annotation rendering, cropping and transformations |
| Vision | OCR later |
| ImageIO | Screenshot encoding |
| SwiftData | Local capture metadata |
| OSLog | Structured diagnostics |
| ServiceManagement | Optional launch at login |

## Project organization
```
SnapShadows/
  App/
    SnapShadowsApp.swift
    AppDelegate.swift
    AppState.swift
  Core/
    Capture/
      CaptureCoordinator.swift
      ScreenshotEngine.swift
      RecordingEngine.swift
      CaptureConfiguration.swift
    Audio/
    Encoding/
    Recovery/
    Permissions/
    Storage/
    Hotkeys/
  Features/
    MenuBar/
    CaptureOverlay/
    ScreenshotEditor/
    RecordingControls/
    VideoPreview/
    CaptureHistory/
    Settings/
  Shared/
    Components/
    Models/
    Extensions/
  Resources/
  Tests/
  UITests/
```
Use an actual buildable Xcode project with macOS app target and XCTest target. Match any existing repo structure rather than destructively regenerating it.

## Capture pipeline
UI → CaptureCoordinator → target resolver/content filter → screenshot service OR recording service → media storage → metadata/preview.

Recording pipeline: SCStream screen/video, system audio, microphone (where available) → direct recording output OR custom AVAssetWriter → temporary recording location → finalization/validation → final destination. Keep media writing away from the main actor. Use a single session owner, serialized state changes and idempotent cleanup.

### Backend decision (technical spike)
Start by prototyping SCRecordingOutput available on the macOS 15 baseline. Check supported file types, codecs, actual output dimensions, audio source support, callbacks, recorded duration/file size and failure handling in the installed SDK. Do not invent pause/resume, track mixing or bitrate methods. If direct output cannot satisfy required controls, choose AVAssetWriter for those requirements; avoid maintaining two complete backends unless clearly justified. Validate each audio track and resulting playback. Defer advanced pause, separate tracks, precise bitrate and recovery until proven.

### Protocol boundaries (conceptual, not compiled signatures)
- CaptureTargetResolver: enumerate targets with permission-aware handling; resolve current display/window IDs.
- CaptureCoordinator: serialize configuration, permissions, start/stop/cancel, interruptions and UI state.
- ScreenshotCapturing: async still capture; return pixels and metadata.
- RecordingSession: async start/stop, status events, supportedCapabilities; pause/resume only if implemented.
- MediaStore: unique output names, temp files, validation, atomic final move where possible.
- CaptureHistoryStore: metadata records, stable IDs, missing file reconciliation.
- PermissionService: status, permission requests and user guidance.
- Diagnostics: session IDs, structured events and sanitized counters.

### Configuration and session types
CaptureTarget (display/window/region), CaptureMode, CaptureConfiguration (target, dimensions, max FPS, audio sources, cursor, destination, format), CaptureResult (file URL, size, dimensions, duration, format), RecordingState (idle/selecting/preparing/recording/paused/stopping/finalizing/completed/failed), RecordingStatus (elapsed time, bytes, available disk, optional audio levels). Avoid exposing paused state until the backend supports it.

## Media handling
- Use ScreenCaptureKit screenshot APIs and content filters where supported. Apply backing scale correctly; distinguish points from output pixels.
- Resolve selected target and crop in documented coordinate spaces; test across Retina/mixed-scale displays and negative origins.
- For video preserve aspect ratio, fit bounds and avoid stretching/upscaling. Configure frame interval and output size; measure results with media metadata.
- H.264/AAC and a supported container first. HEVC or alternate formats only after verified. Never label a MOV file MP4 without actual conversion.
- For custom writing use media timestamps on a common timeline, bound queues, honor writer backpressure, don't silently drop audio, and avoid retaining unbounded buffers. Track drops and errors. Finalize once.
- Handle output location security-scoped access where applicable. Use unique filenames; stage with a partial name; only mark completed after playable media verification and successful move. Keep recoverable data if a move/export fails.
- Store original captures as standard files. SwiftData stores only metadata, bookmarks/paths and optional favorites.

## Permissions, privacy and distribution
Request screen-recording and microphone access only as needed. Include required usage descriptions/entitlements for chosen distribution/sandbox strategy. Respect macOS privacy restrictions and protected content; never attempt bypasses. Use supported picker where practical. Determine signing, sandbox and notarization strategy during project setup; do not weaken platform security to make testing pass. Direct GitHub distribution is the initial assumption, not a commitment against sandboxing.

## Recovery strategy
MVP: finalize on controlled interruption whenever possible, preserve partial output if it may be salvageable, show accurate failure status. No guarantee of recovering an unfinished MP4.
Later: investigate finalized small segments plus atomic recovery manifest recording timestamps, paths, settings and completion status. On restart, offer explicit recovery of completed segments. Stitch only after compatibility/continuity checks; verify output before deleting segments. Crash recovery, arbitrary termination and machine power loss require dedicated tests.
