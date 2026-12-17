# Known issues and open risks (updated 2026-12-15, 0.2.0)

**[Round 13 · Build 17 recording and Recent](CRUCIBLE_2026-12-17_R13.md)** · One successful run cannot exclude intermittent freezes. The harness used its own window and tone. It did not test microphone input, other apps, steady 30 fps or recovery from a real capture service stall. Increasing audio bytes can hide a frozen picture. Physical menu clicks and spoken VoiceOver remain open.

**Round 13 · build 17** · An audio writer that reports no progress for 12 seconds raises a warning. Increasing byte counts can mask frozen video and batched reports may cause false alarms. The warning clears on progress and does not stop capture. The follow-up above covers the 30-minute test tone. Microphone input, other applications, manual clicks and spoken feedback remain unverified.

**Round 12 · 0.3.1 build 16** · [Review](CRUCIBLE_2026-12-17_R12.md). macOS still ends recordings under startup-disk pressure, and the app can now only warn. Audio recordings have no stall check or reconnect. Synchronization was measured over at most 374 s with one tone source. The microphone, other applications' sound, VoiceOver and physical menu clicks remain open.

**Round 11 · 0.3.1 build 15** · [Review](CRUCIBLE_2026-12-17_R11.md). Recovery cannot reconstruct lost frames. Sources that omit idle notifications could trigger a false stop. Real display changes, microphone and system audio, VoiceOver and physical menu clicks remain open.

**Round 10 · 0.3.1 build 14** · [Review](CRUCIBLE_2026-12-17_R10.md). A service stall without a disconnect can still lose motion, and nothing restarts the stream. A silent pause shorter than about one second between moving stretches is still reported. System audio, microphone capture, multiple physical screens, VoiceOver and real mouse interaction need further testing.

**Round 9 · 0.3.1 build 13** · [Review](CRUCIBLE_2026-12-17_R9.md). A service stall without a disconnect can still lose motion. The warning can also flag intentional pauses. System audio, microphone capture, multiple physical screens, VoiceOver and real mouse interaction need further testing.

**Round 8 · 0.3.1 build 12** · [Review](CRUCIBLE_2026-12-17_R8.md). Long moving windows can still show multi-second freezes. Audio uses the original system recorder and still needs low-storage, mic and synchronization tests. Whole-display, picker, sleep and permission changes need dedicated trials.

**Round 7 · 0.3.1 build 11** · [Review](CRUCIBLE_2026-12-17_R7.md). Long recording and intermittent menu visibility remain blocked. The advisory cannot prevent a system storage interruption.

**Round 6 popover follow-up** · In six fresh launches of an isolated build 10 test copy, the popover missed 19, 0, 0, 0, 0, 0 expected states respectively in sets of 40 presses. The probe checks window geometry 420 ms after each Accessibility press. A missed toggle can shift subsequent expectations. The count measures mismatched states, not independent defects. The cause is unresolved. The probe now prints the press number and the expected and observed states on each mismatch.

**Round 6 · 0.3.1 build 10** · [Review](CRUCIBLE_2026-12-17_R6.md). Long capture remains blocked. macOS may interrupt recording even when the chosen destination has ample space.

**Round 5 · 0.3.1 build 10** · [Review](CRUCIBLE_2026-12-16_R5.md). A 30-minute moving test showed multi-second gaps. Recording continuity remains blocked.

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

## Crucible 2026-12-16 (branch crucible/2026-12-16)

Fixed this cycle: the low-disk stop that never fired (cached free space), raw ScreenCaptureKit stop messages, raw messages when the save drive is disconnected mid-recording, the PNG wording for JPEG/HEIC failures, and the in-process symbolication that could stall tests on a permission prompt. Open:
- **macOS can stop a recording for storage it doesn't name.** replayd ended a 1080p60 recording after 24 min with -3822 while CacheDelete was purging the startup disk (92 % used, 11.6 GB swap); the save volume had 377 GB free. The app saves what was recorded and now explains it, but cannot prevent it.
- **Frame delivery collapses after about 5 minutes without keyboard or mouse input** (hidden-window harness). ScreenCaptureKit delivered 5–30 fps instead of ~55 for 12.5 minutes in the first endurance run, 3 minutes in the 60-minute run and twice for 4 minutes in the 4K run. In the four stretches where idle time was logged (one with display- and system-sleep assertions held), the slowdown started within 10 s of idle time reaching 300 s and ended at the first input; it never happened below 300 s. The harness's own rendering stayed at 100 Hz, app memory and CPU were flat, the screen was not locked, the screen saver and display sleep are off, GPU load alone (93–96 %) did not cause it, App Nap did not either, and holding display- and system-sleep assertions did not prevent it. Whether a visible window or a whole display is affected is untested: record a playing video for 10 minutes without touching the Mac.
- **A pulled-out save drive loses the recording in progress.** The partial stays on the drive without its index (unplayable) and is listed as unfinished after reconnecting; the stop now explains itself.
- **A sudden fill of the last 128 MiB within one 3 s check can still beat the low-disk stop.** In the test the stop came first and the movie was saved, but SCRecordingOutput itself never reports ENOSPC, so a faster writer than the check would leave an unplayable partial (kept, never deleted).
- **A partial left by a crash is usually playable but is only listed as unfinished.** replayd finalizes it when the app dies; the user has to rename it. Offering "Keep as recording" would save a step.
- **Recent Captures checks only the newest 400 media files.** A save folder with more than 400 newer images or movies from other apps (Downloads, Desktop) shows no recent captures. Scanning further costs about 30 µs per file on this disk (1.5 s for 50,000).
- **History scans grow with folder size:** median 96 ms for 10,000 captures and 659 ms for 50,000 (background, cancellable, perf lock, load ≈ 24).
- **The XCTest host reads the owner's preference domain** (`AppDelegate`'s model uses `UserDefaults.standard`); it does not write it. Tests themselves use `MemoryPreferences`.
- Not exercised: the real region overlay, window picker, floating preview and menus on screen (no desktop control), audio sync, sleep/wake during a recording, Retina or mixed-scale displays, display unplug or scale change on real hardware (removal is covered through the coordinator seam), permission revocation on a real account (covered through the seam), display sleep or idle system sleep during a recording (the app holds no power assertion while recording; this Mac never sleeps).
