# Product specification

## Mission and audience
SnapShadows is the fourth proposed app in ShadowCode's open-source product family alongside StreamShadows, ClipShadows and VoiceShadows. It replaces the need for paid screenshot and recording tools for common Mac workflows, without copying their interfaces. Developers, support teams, educators and creators should be able to capture a bug, tutorial or product demo in seconds.

**Promise:** Native screen capture for macOS. Powerful by design. Free by principle.

## Principles
- Native first: SwiftUI, AppKit, SF Symbols, standard system interaction conventions.
- Dependable recording comes before cosmetic effects.
- Menu-bar-first, minimal idle footprint, optional history and editor windows.
- All media is local; transparent storage; no mandatory login, cloud, telemetry or network services.
- No watermark, artificial recording time limit or paywalls.
- Accessible with keyboard, VoiceOver, light/dark appearance and reduced motion.

## Core workflows
### Screenshot
1. Invoke menu bar or configurable global shortcut.
2. Choose display, window or region; optionally set a timer.
3. Capture at native pixel resolution; hide capture UI before acquiring.
4. Present a thumbnail/preview; save, copy, edit or discard.
5. Persist media in a user-selected folder and index its metadata. Repeat last region if still valid.

### Recording
1. Select display, window or region (preview actual target).
2. Set quality, frame rate, audio inputs and cursor visibility.
3. Validate permissions and available disk space; optionally count down.
4. Start; indicate active recording with elapsed time, input levels and stop control.
5. Stop or handle interruption; finalize the file; verify playback and reveal it in Finder.
6. Preview, trim, share or export. Preserve original until export succeeds.

## Screenshot functionality

| Feature | Target |
|---|---|
| Full display, window, region | MVP |
| Multiple displays and mixed Retina scale | MVP |
| PNG, clipboard, local file save | MVP |
| Repeat last region, capture timer | V1 |
| JPEG and HEIC export | V1 |
| Crop, arrows, rectangles, circles, text, freehand, highlight | V1 |
| Undo/redo, line width/color and numbered callouts | V1 |
| Blur and irreversible pixel redaction on exported copy | V1 if verified |
| OCR text extraction (Vision) | V1.1 |
| Pinned floating screenshot | V1.1 |
| Presentation framing, padding, rounded corners and background | V1.1 |
| Scrolling screenshot stitching | V2 |

Annotation edits should be non-destructive until export; permanent redaction must flatten the pixels and remove source content from the exported file rather than merely cover it visually. Do not advertise redaction guarantees before reviewing the export path.

## Recording functionality

| Feature | Target |
|---|---|
| Display/window/region capture | MVP |
| 1080p maximum, 720p and 480p presets | MVP |
| 30 FPS default, 60 FPS option after performance validation | MVP/V1 |
| 24 FPS option | V1 |
| System audio, microphone, device selection | MVP/V1 |
| H.264 video plus AAC audio, MP4/MOV as supported | MVP |
| Visible cursor option, countdown | V1 |
| Recording controls, elapsed time, audio level | MVP/V1 |
| Pause/resume without corrupting timestamps | V1 after pipeline validation |
| HEVC option | V1.1 |
| Lightweight preview and trim | V1 |
| Webcam overlay, automatic cursor zoom, GIF | Later |

The recorder downscales to fit the selected output bounds while preserving aspect ratio. Do not stretch ultrawide/portrait targets or upscale small regions unnecessarily. Choose valid encoder dimensions (even pixels where required). Screenshot resolution is independent of video quality. Keep orientation behavior explicit: portrait bounds may be swapped to 1080 × 1920 if that policy is approved and tested. Do not promise 60 FPS on every Mac.

### Illustrative quality presets
H.264 compact 4 Mbps, balanced 8 Mbps, high 12 Mbps, maximum 20 Mbps. Precise bitrate control is a future/custom writer feature, not a guarantee of the direct recording API. With an illustrative single 192 kbps audio stream, approximate decimal GB = (video Mbps + 0.192) × duration in minutes × 60 / 8000. At 30 minutes and 8 Mbps, about 1.84 GB. Actual encoded sizes will vary.

## Capture history
Native grid/list with image thumbnails, video duration, creation date, file size, resolution, format and search. Finder reveal, Quick Look, drag and drop, favorites and safe deletion. Store files in the user-selected folder; store only metadata and references in the app database. Handle externally moved or deleted media gracefully. Never delete original media implicitly.

## Future differentiated tools
- ShadowReplay: explicit opt-in rolling screen buffer (30/60 seconds) with visible status and bounded retention.
- ShadowPin: floating screenshot references.
- ShadowText: on-device OCR.
- ShadowPrivacy: supported app exclusions and manual redaction.
- ShadowFrame: polished presentation backgrounds.
- ShadowTrim: quick video trim.
- ShadowRepeat: instant last-region screenshot.
- ShadowDiagnostics: recording health and diagnostic summaries.
- Optional Open in ClipShadows / VoiceShadows integrations only after confirming compatible formats.

## Out of scope
Cloud storage, collaboration, AI, full video editing timelines, streaming, Windows/Linux, subscription billing, and compulsory accounts. Avoid becoming a second video editor or duplicating existing ShadowCode apps. Do not implement all future features in the initial release.
