# Improvement backlog (prioritized, 2026-12-15)

**Round 12 · 0.3.1 build 16** · [Review](CRUCIBLE_2026-12-17_R12.md). Run a complete 30-minute audio recording once the startup disk has more free space, and repeat it with the microphone on a dedicated device. Record another application's sound only with the owner's consent. Then measure 30 fps cadence again with someone active at the Mac.

**Round 11 · 0.3.1 build 15** · [Review](CRUCIBLE_2026-12-17_R11.md). Repeat on a static display and a physical second screen across display mode changes. Verify the same selection, an accurate end time, real mouse dismissal and continuous audio.

**Round 10 · 0.3.1 build 14** · [Review](CRUCIBLE_2026-12-17_R10.md). Inject a stall with no callbacks of any status into a generated moving window and test a bounded restart. Check frame intervals, preserved media, false warnings on still pauses and Stop latency in every run.

**Round 9 · 0.3.1 build 13** · [Review](CRUCIBLE_2026-12-17_R9.md). Record a continuously moving fixture across display changes and interrupt audio on a dedicated device. Check frame intervals, audio drift, preserved media and menu focus in every run.

**Round 8 · 0.3.1 build 12** · [Review](CRUCIBLE_2026-12-17_R8.md). Compare a visible source with the same synthetic window hidden, logging source draws, frame callbacks and writer stalls on a dedicated display. Require full duration, no backward timestamps, no gaps over 0.5 seconds for continuous motion and a playable recovery file after interruption.

**Round 7 · 0.3.1 build 11** · [Review](CRUCIBLE_2026-12-17_R7.md). Repeat the complete moving window trial with more startup space and track menu changes separately from focus loss. Keep the duration, full decode and 0.5-second cadence requirements. Require all 40 requested visibility changes per launch.

**Round 6 · 0.3.1 build 10** · [Review](CRUCIBLE_2026-12-17_R6.md). Repeat both durations with more startup storage available and retain simultaneous source and encoded timestamps. Require full duration, a complete decode and no interval above 0.5 seconds on the moving pattern.

**Round 5 · 0.3.1 build 10** · [Review](CRUCIBLE_2026-12-16_R5.md). [Five follow-up experiments](LEARNING_LOOP.md) include a decision check for each pass. A 30-minute moving test showed multi-second gaps. Recording continuity remains blocked.

[Continuous review](LEARNING_LOOP.md) · Run `python3 -B .ai-learning/loop.py` for the current priorities, evidence and next experiments.

1. Owner: one hands-on pass of the 0.2 flows (floating preview, clipboard-only Save, Trash, Open Recent, permission card on a fresh account, status item colors). Record results in TEST_HISTORY.
2. Owner: Developer ID certificate for notarized distribution; then a versioned release script (zip + SHA-256) next to install.sh.
3. Measure a 30–120 min 1080p recording: memory, CPU, energy, finalization time vs the new size-based watchdog.
4. Audio sync test with a tone + clap marker (system audio, mic, both).
5. Shortcut key recorder (press a combination) with system-shortcut detection, keeping the picker as fallback.
6. VoiceOver and keyboard-only pass of the selection overlay and the floating preview (the panel's labels are now asserted by a test).
7. Optional cleanup of old clipboard-only temp files at launch (only files SnapShadows created, older than a day), if the owner wants it.
8. Test Native @ 60 fps on a Retina display; consider HEVC for sources above 4096 × 2304.

## After Crucible 2026-12-16

1. Owner: Developer ID Application certificate, `xcrun notarytool store-credentials`, notarize and staple (see CRUCIBLE_2026-12-16.md), then a hands-on pass of the overlay, window picker and floating preview.
2. Offer "Keep as recording" for a playable `SnapShadows-<UUID>.partial.mov` left by a crash (replayd finalizes it); it would rename, never delete.
3. Watch `recordedFileSize` against free space and media time: if the file stops growing while frames should be arriving, stop and finalize early. Needs a way to tell a static screen from a stalled writer.
4. Frame delivery after 5 minutes of user idle (KNOWN_ISSUES): check with a visible window and a whole display. Holding display- and system-sleep assertions (`beginActivity([.userInitiated, .idleDisplaySleepDisabled, .latencyCritical])`) did not prevent it in the harness, so that is not the fix. If real recordings are affected, file Apple feedback with the harness and say so in the README. Separately, decide whether a recording should keep the display awake on Macs with display sleep on (untested here: this Mac never sleeps).
5. Recent Captures: bound the scan by time rather than a fixed 400 files, or remember the newest tagged file name between scans.
6. Point the XCTest host's `AppModel` at an in-memory or suite store so tests never read the owner's preferences.
