# Known issues and open risks (updated 2026-12-15, 0.2.0)

- No Developer ID certificate on the build Mac: builds are signed with the Apple Development identity (install.sh) or ad hoc, and cannot be notarized. Public binary distribution is blocked on a Developer ID Application certificate.
- Not verified with a person at the screen this cycle: the floating preview in the running app (hover pause, Escape, drag-out, Liquid Glass look on macOS 26/27), clipboard-only Save, Move to Trash, File → Open Recent, status item states, the permission card on a fresh Mac (request, deny, re-grant), and click highlighting in a real recording.
- Long-duration recording (2 h at 1080p), audio sync with system audio + mic, the window-picker flow, real Retina/mixed-scale/portrait displays (only two 1× displays here), VoiceOver end-to-end and Intel hardware remain unverified. Longest verified run: 60 s at 1080p30 (1743 frames, 29.0 fps).
- Finalization watchdog now scales with file size (30 s + 10 s/GiB, max 5 min). Actual finalization time for multi-GB files is still unmeasured.
- Microphone disconnect is only treated as fatal when no default input remains; whether ScreenCaptureKit follows a changed default device is unverified.
- Clipboard-only screenshots stay in the system temporary folder (`$TMPDIR/SnapShadows Clipboard`) until macOS purges it; SnapShadows does not clean it.
- Recent Captures only finds files saved by 0.2+ (tagged) or named with the 0.1 pattern; a 0.1 user who renamed files will not see them listed.
- Native resolution at 60 fps on a 5K/6K display (4096 × 2304 output) is untested here; it may exceed what the encoder sustains.
- Shortcut editing is two pickers, not a key recorder; letters/numbers only, US key positions.
- `default.profraw` can appear in the repo root after coverage runs (ignored by git).

## 0.2.3

A single first-launch sample was slower. See [repeat measurements](PERFORMANCE_BASELINE.md). Real VoiceOver, long audio recordings, mixed-scale displays, external receivers and Gatekeeper on a fresh Mac remain open. Automatic copying may already have placed a full image on the clipboard before cropping.

## First batch (branch improve/first-batch)

- Capture on mouse release is covered by unit tests of the decision function only. The overlay itself (`SelectorCanvas`, private AppKit view) has not been driven by hand or by a UI test: Shift latching through `flagsChanged`, the window closing inside `mouseUp`, the cursor after capture, and multi-display/Retina behaviour are unverified.
- Shift during a drag previously did nothing; it now means "adjust first". Shift still gives ten-point arrow steps afterwards. Space during a drag still replaces the outline with the centered selection (unchanged).
- CI risk: the workflow uses the `xcode-27` hosted image and `/Applications/Xcode_27.1.app` (the toolchain this repo is built with locally). It has not run yet. If that label is unavailable to the repository's plan or Xcode 27.1 is removed from the image, the job will not start or fail at toolchain selection; fall back to `macos-26` with Xcode 26.x, which may report different Swift 6.x diagnostics under warnings-as-errors. Hosted runners have no screen-recording permission; current tests do not need it, but a future test that does would fail only in CI.
