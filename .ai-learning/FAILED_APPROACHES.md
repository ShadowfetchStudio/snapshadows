# Failed or rejected approaches

- Automating the system window picker (SCContentSharingPicker) via accessibility timed out in earlier sessions. Use the WindowProbe executable with a known window ID for media-path checks instead.
- A custom AVAssetWriter backend was considered and deferred: it would take ownership of synchronization and backpressure without a demonstrated requirement (bitrate, separate tracks, pause).
- Measuring a menu-bar app's launch by polling `CGWindowListCopyWindowInfo` for a window owned by its PID: on macOS 26+/27 the status item window is not owned by the app, so nothing is ever found. Use in-app marks instead. (Cycle 2)
- Walking a SwiftUI `NSHostingView` with `accessibilityChildren()`/`accessibilityLabel()` in-process returns nothing; use the AX C API. (Cycle 2)
- Reviewing Liquid Glass UI from `cacheDisplay` renders: the glass buttons and background are missing. Render the material fallback. (Cycle 2)
- `SCStreamConfiguration.queueDepth = 4` at 60 fps: only ~44 fps delivered. Use 8. (Cycle 2)

## 0.2.3 · Preview

Geometry tests passed while actual pointer tracking failed. A second bug saved a stale 43 × 44 selection through the shortcut after resizing. Use native pointer tracking including mouse-up, one set of commands across widths and the live selection binding at invocation. Always replay draw, resize, move and keyboard export, then compare decoded output to source coordinates.

## Crucible 2026-12-16

- Recording an offscreen window of the harness through ScreenCaptureKit: fails with -3811. Put it just below the desktop picture level instead.
- Setting a temporary resource value on a URL to prove a stale-cache read: Foundation still fetched the live free-space value, so the test proved nothing. Write real data and require the reported free space to drop.
- Swift `print` into a pipe is block-buffered: a 30-minute harness log stayed empty until 4 KB accumulated. `setvbuf(stdout, nil, _IOLBF, 0)` at startup.
- **Keeping frame delivery up during user idle with power assertions** (2026-12-16): `ProcessInfo.beginActivity([.userInitiated, .idleDisplaySleepDisabled, .latencyCritical])`, confirmed in `pmset -g assertions`, did not stop the slowdown after 5 minutes of idle in a 25-minute run.
