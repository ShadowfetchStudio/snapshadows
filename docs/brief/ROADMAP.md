# Roadmap and backlog

Deliver one stable vertical slice at a time. No dates are promised; effort depends on actual capture and encoding behavior.

## Phase 0 — Project foundation
- Inspect existing repo (if any), installed Xcode and deployment SDK.
- Establish buildable SwiftUI/AppKit app and test target; macOS 15 baseline proposal.
- Define typed capture configuration, service protocols and state model.
- Decide initial distribution/sandbox/signing approach; document assumptions.
- Prototype a minimal screen recording and inspect result on actual hardware early.

## Phase 1 — Screenshot foundation (first Codex milestone)
- Menu bar entry, permissions surface, native target selection.
- Capture one display/window with ScreenCaptureKit and save PNG; clipboard support.
- Region selection with Retina coordinates, Escape cancellation and overlay cleanup.
- Configurable global shortcuts, settings for save location, repeat-last-region and timers as appropriate.
- Basic state/dimension/storage tests and manually verified screenshot playback/viewing.

## Phase 2 — Recording foundation
- A reliable screen recording vertical slice using validated backend.
- 1080p30 main preset; then 720/480 and 60 FPS after measurement.
- Display/window/region targeting; encode audio/video, save supported format.
- Microphone/system sound toggles, stream status, controls and valid stop.
- Preview recorded video and reveal in Finder. Test growing file and audio behavior.
- Add pause/resume only if implementation is correct, not as a disabled marketing promise.

## Phase 3 — Hardening
- Disk monitoring, output failure recovery, interruption handling and sanitized diagnostics.
- Bounded memory/queue, timestamps and synchronization checks.
- Two-hour recordings, multi-monitor tests and repeat start/stop.
- Recovery manifest/segments only if necessary and after simple pipeline is stable.

## Phase 4 — Editing and utility
- Native annotation canvas, crop, arrows/shapes/text, undo/redo and copy/export.
- Redaction and blur with correct semantics; verification before advertising.
- Video trim/export and expanded capture history.
- Add remaining priority features without growing a full editing suite.

## Phase 5 — Polish and open-source release
- Native accessibility, UI consistency, keyboard shortcuts and performance.
- README with screenshots, install instructions, privacy details, compatibility and known limitations.
- CONTRIBUTING, issue templates, changelog and test instructions.
- Evaluate MIT (permissive adoption) vs GPLv3 (copyleft for distributed derivatives); user must choose before applying license.
- Signed/notarized GitHub releases where appropriate, development build instructions and checksum.
- Do not push to GitHub or create a remote repo without explicit user instruction.

## Later, not MVP
OCR, pin, polished frames, scrolling capture, opt-in replay, webcam overlay, cursor zoom, GIF export, custom encoding, advanced privacy filtering and integrations with other ShadowCode products.

## Suggested first public release checklist
- Reliable screenshot and recording (verified on Mac).
- Core keyboard-friendly native UI and file export.
- No account, subscription, watermark or telemetry by default.
- Clearly documented compatibility and feature limitations.
- Test report and reproducible build.
