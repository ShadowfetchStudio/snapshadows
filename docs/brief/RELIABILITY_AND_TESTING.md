# Reliability, acceptance and test plan

## Non-negotiable
A recorder is only useful if its output is usable. Prioritize correct finalization, bounded memory, audio synchronization, clean cancellation, useful errors and intact existing files. Never report success before the media is finalized and validated. Do not promise crash-proof recording.

## Failure handling

| Event | Required behavior |
|---|---|
| Low disk space | Periodically check destination/temp volume capacity; warn and stop with headroom for finalization. Make thresholds configurable/testable. |
| Disk write error, unavailable disk, output move fails | Stop safely, preserve usable partial or completed files, show recovery location and specific error. |
| Microphone disconnects | Continue video if feasible, notify user and log sanitized event; do not fabricate audio. |
| External monitor disconnects | Safely finalize or ask user to restart with another target. |
| Captured window closes | Stop and preserve completed content, not an endless blank recording. |
| Sleep/wake | Attempt controlled stop/finalization on sleep where feasible; recover finalized segments later. Do not rely on guaranteed time before suspension. |
| Encoder cannot keep up | Bounded queues; measure drops; keep UI responsive; prioritize stable timestamps. |
| App crash / forced termination | Recover completed segments only where implemented; surface recoverable partial paths; report that unfinished media may not survive. |
| Permissions denied or revoked | Stop/error safely, explain which permission and how to enable. No bypass. |
| Quit during recording | Confirm stop and save, or cancel quit. |
| Audio sync drifts | Common media timeline, track discontinuities, verify alignment via test recordings. |
| Multiple concurrent actions | Reject/serialize start/stop; never attach two writers to the same output. |
| Cancel during selection/countdown | Release overlays, timers, resources; return to idle without creating junk files. |

## Unit tests (automatable)
- Aspect-ratio fit, rounding and encoder-compatible dimensions across landscape, portrait, ultrawide and tiny regions.
- Coordinate transforms and backing scale; negative display origins.
- Configuration validation and unsupported capability handling.
- State-machine transitions, duplicate stop, start failure and cancellation.
- Filename collisions, destination errors, partial files and finalization.
- Disk threshold calculation using injected filesystem/volume metrics.
- Capture history missing paths and explicit deletion semantics.
- Redaction export removes underlying pixels (when implemented).
- Mock-based interruptions, permission denial and callback ordering.

## Manual and integration tests on a real Mac
| Scenario | Acceptance |
|---|---|
| Full display, window, selected region | Correct content and framing; no unintended overlays. |
| Retina vs non-Retina; mixed-scale displays | Screenshot pixel dimensions correct; video preserves aspect ratio. |
| 1080p30 and 1080p60 | Actual metadata within configured cap; playable export; measure dropped frames and hardware load. |
| 720/480 and portrait/ultrawide | No distortion or unintended crop. |
| No audio / mic / system / both | Expected tracks/sound, no unintentional mic recording. |
| 2-hour session at supported presets | Finalizes, plays end-to-end, bounded memory, no major drift or UI lockups. |
| Repeated start/stop cycles | No resource leaks, stale state or duplicate files. |
| Low disk and unwritable/moved destination | Warning, safe stop and honest recovery state. |
| Mic, display or window loss; sleep; quit | Controlled failure behavior per matrix. |
| Permission denied/revoked | Clear guidance, no hidden recording. |
| Pause/resume (if offered) | Correct elapsed duration, no unintended gap or drift. |
| Light/dark mode, keyboard, VoiceOver | Navigation and labels usable. |
| Restore after crash (if offered) | Only valid completed segments recover; original files preserved. |

## Proposed performance targets
- 1080p30 reliable baseline; 1080p60 is an opt-in target, not a universal promise.
- No unbounded queue or memory growth over a two-hour run.
- Responsive menu and stop controls during heavy capture.
- Measure actual video frame delivery, dropped frames, file size, CPU, memory, and audio drift. Set numeric budgets after the prototype on representative hardware, rather than making invented guarantees.
- No artificial recording time cap; disk capacity and OS limits still apply.
- Diagnostics should include technical counters, not captured content, private file names or audio.

## Release gate
Build and run on macOS 15+ using Xcode. Record test results with hardware, OS, preset, duration, observed performance and errors. Confirm permissions behavior, file playback, failure recovery, accessibility and release installation. Test Apple Silicon and Intel if claiming both. A Linux or headless build cannot prove screen recording or native UI behavior. Do not mark manual tests as passed without actually running them.
