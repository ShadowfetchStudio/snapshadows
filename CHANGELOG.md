# Changelog

## Unreleased

Build 17 shows a warning in the menu bar and recording panel if macOS reports neither more recorded time nor more bytes for 12 seconds during audio recording. Stop remains available. Progress clears the warning. The test runner now builds both audio and silent probes and reports interrupted captures as failed checks after inspecting the saved movie.

A recording with audio that macOS ends early now says so instead of looking like a normal save. Hiding the app or the recorded window no longer stops a silent recording. Silent 60 fps recording now averages 60 fps on a 100 Hz display instead of about 56. [Round 12 results and open checks](.ai-learning/CRUCIBLE_2026-12-17_R12.md).

Silent recording now checks for a stalled capture service and preserves usable footage when callbacks stop. The menu panel ignores stale mouse and keyboard events from an earlier opening. [Round 11 results and open checks](.ai-learning/CRUCIBLE_2026-12-17_R11.md).

The gap warning now ignores a deliberate still pause. ScreenCaptureKit keeps reporting unchanged content while a window is still, and the silent recorder now counts those reports as proof that capture was running. [Round 10 results and open checks](.ai-learning/CRUCIBLE_2026-12-17_R10.md).

The menu uses a nonactivating panel with explicit outside-click and Escape handling. A failed silent reconnect stops at the last connection boundary instead of adding a frozen tail. [Round 9 results and open checks](.ai-learning/CRUCIBLE_2026-12-17_R9.md).

Silent recording now writes fragmented H.264 movies in the selected folder. The app preserves written frames after a timeout and can reconnect once to the same source after an interrupted connection. [Round 8 results and open checks](.ai-learning/CRUCIBLE_2026-12-17_R8.md).

Build 11 warns about low startup storage before recording. The long capture still stopped early after 1050.792 seconds. [Round 7 results and open checks](.ai-learning/CRUCIBLE_2026-12-17_R7.md).

Repeated popover checks exposed intermittent visibility mismatches. The probe now identifies individual failing presses.

All 100 rapid recording cycles saved a movie. macOS stopped all three longer recordings early with a low-storage warning. [Round 6 results and open checks](.ai-learning/CRUCIBLE_2026-12-17_R6.md).

The capture probe now checks the longest frame interval as well as the number of frames. [Round 5 results and open checks](.ai-learning/CRUCIBLE_2026-12-16_R5.md).

Added a [continuous review](.ai-learning/LEARNING_LOOP.md) with measured baselines, five prioritized experiments and automated checks for missing evidence and stale updates.

The window probe now decodes every recording and flags sparse motion even when file duration looks correct. The intermittent frame delivery issue remains open.

Removed the popover transition animation so rapid presses reliably reopen the controls. Incomplete staged apps are rejected before replacement. [Verification](.ai-learning/CRUCIBLE_2026-12-16_R4.md).

### SnapShadows for Mac · 0.3.1 build 10

Build scripts now stage the complete Mac app before replacing the previous output in one filesystem operation. A mismatched bundle identifier stops replacement. See the [Crucible review](.ai-learning/CRUCIBLE_2026-12-16_R4.md).

## 0.3.1 — 2026-12-16

Crucible Round 2 reliability, recovery, accessibility and security refinements (build 8).

**Recording and recovery**
- Recover playable `.partial.mov` files left by an interrupted session directly from the capture panel with a new **Recover** button. SnapShadows verifies playability, duration, H.264 video track and decodes a real frame before promoting via `RENAME_EXCL`; unplayable files are never modified or deleted.
- Keep the Mac and display awake during active recordings using a balanced `ProcessInfo` activity assertion, released on finalization or failure.

**Recent captures, previews and region selection**
- Recent Captures now scans past 400 unrelated files in busy folders (up to 5,000 candidates within a 150 ms budget) so tagged captures remain visible in folders like Desktop or Downloads.
- Serialize Save and Move to Trash per file URL so rapid double-clicks or concurrent actions no longer race or trigger spurious alerts.
- Pressing **Space** during an active mouse drag in the region overlay now keeps adjust mode active instead of auto-capturing on mouse-up.
- Replace duplicate toolbar shortcut layouts in the preview window with a single live action bar.
- Avoid caching decoded verification/clipboard bitmaps in ImageIO and drain them inside `autoreleasepool`.

**Accessibility, security and tests**
- Refresh the menu-bar popover's Reduce Motion animation setting live each time it opens.
- Announce clearer VoiceOver labels for recording quick toggles (`System audio`, `Microphone`, `Show pointer`) and recovery actions.
- Reject symlink sources and symlinked clipboard directories in `MediaStore`, and sanitize adopted filenames (including Unicode bidi overrides).
- Isolate the XCTest host from `UserDefaults.standard` using `EphemeralPreferences`.
- 81 automated tests (up from 74 in 0.3.0), verified clean under Debug, Thread Sanitizer (TSan), and Address/Undefined Behavior Sanitizer (ASan/UBSan). See the [Crucible Round 2 report](.ai-learning/CRUCIBLE_2026-12-16_R2.md).

## 0.3.0 — 2026-12-16

Changes since the 0.2.1 release. This includes the 0.2.3 (6) local candidate, which was never published.

**Screenshots and crops**
- Capture a screenshot region as soon as you release the mouse, like ⌘⇧4. Hold Shift while dragging to keep the outline and adjust it first. Turn this off in Settings → General → Capture when I release the mouse. Recording regions still wait for Record, and clicks or selections under 2 points never capture.
- Drag, move and resize a crop in the fitted preview. Save a separate PNG with ⌘S or share or copy just the selected pixels. The original remains unchanged.
- See new files in Recent sooner. Switching folders clears the previous list immediately on refresh.
- Preserve newer clipboard contents when an older image finishes preparing.
- Keep long Unicode names within the file component budget and handle duplicate names.
- A JPEG or HEIC screenshot that can't be saved no longer reports an incomplete PNG.

**Recording**
- Stop and save a recording before the disk fills. The low-space check read a cached value, so a recording onto a filling disk kept going until the disk was full and the movie was left unplayable.
- Explain recordings that macOS stops: low storage (which can happen when the startup disk is nearly full, even if the save folder has room), revoked screen access, or the system ending the stream. Previously these showed system text such as "Unknown stream error".
- If the save folder's drive is disconnected during a recording, say that the folder is unavailable and that the recording could not be written, instead of "The file couldn't be opened" and "Failed due to failure to process first sample buffer".

**Install, tests and tools**
- `scripts/install.sh` keeps existing recovery folders intact during updates and refuses symbolic links and unrelated items at the install destination.
- Run the tests and the Release build (warnings are errors) on GitHub Actions for every push and pull request.
- Tests: recording interruptions through the coordinator, the region chooser driven by synthetic events (cancelling now also clears an unfinished drag inside the view), and fresh free-space reads. XCTest no longer symbolicates failures inside the test host, which could stall on a Removable Volumes prompt.
- `scripts/endurance-recording.sh` records the harness's own hidden window for any length and decodes every frame to count drops; `RecordingEndurance churn` starts and stops recordings at every stage of startup.
- [0.2.3 test results and limitations](docs/ENGINEERING-0.2.3.md) · [Crucible report](.ai-learning/CRUCIBLE_2026-12-16.md)

## 0.2.1 — 2026-12-15

- Choose Region, Window or Entire Display from a shorter menu with native timer, save and folder controls.
- Review captures with labeled actions, video poster frames and a toolbar that adapts to the window width.
- Cancel a Trash confirmation safely. Return no longer accepts it by default.
- See when clipboard-only captures use temporary storage. Read keyboard shortcuts by action, modifiers and key.
- Reduce repeated folder scans and improve the visibility of selection and countdown controls.

## 0.2.0 — 2026-12-15

**Review and keep captures faster**
- A small floating preview appears after each capture with Copy, Save or Show in Finder, and Move to Trash. Drag it into another app, or click it for the full preview. It stays out of your way: it never takes focus, waits while the pointer is over it, and fades in place when Reduce Motion is on.
- Choose what a screenshot does: save it, save and copy it, or copy it to the clipboard only. A clipboard-only shot can still be saved from the preview.
- Save screenshots as PNG, JPEG or HEIC, and name files with your own pattern, such as `{type} {date} at {time}` or `{target} {date}`.
- Recent captures appear in the panel and in File → Open Recent.
- The full preview can now save a clipboard-only shot (⌘S) and move a capture to the Trash (⌘⌫, asks first).

**Recording**
- New Native resolution keeps the source size (up to 4096 × 2304), and recordings can run at 60 fps. At 60 fps SnapShadows now gives the encoder more room, which raised measured delivery from about 44 to about 55 frames per second.
- Optional click highlighting.
- Very long recordings get more time to finish saving instead of a fixed 30 seconds.
- Shutting down, restarting or logging out while recording now stops and saves without waiting on a question.

**Menu bar, settings and setup**
- The menu-bar icon is now a standard symbol that changes with the state: ready, timer, recording in red with the elapsed time, and saving.
- The panel explains screen access on first launch, asks macOS once, and if access is off, opens the exact System Settings pane.
- A full menu bar while SnapShadows is active: File, Edit (so copy and paste work in text fields), Capture with your shortcuts shown, Window and Help.
- Settings gained the after-capture choice, preview style, format and file name pattern (General); resolution, frame rate and click highlighting (Recording). Shortcut warnings now say which action already uses a combination.
- Your 0.1 settings carry over, including the save folder and the copy and preview choices.
- New `scripts/install.sh` installs a signed build to /Applications in place.

## 0.1.1 — 2026-12-15

- Recording watchdogs now measure awake time only, so stopping at system sleep no longer times out on wake and leaves a partial movie that would have finished.
- The capture panel lists unfinished files left by an interrupted session, with Show in Finder. Nothing is deleted.

## 0.1.0 — 2026-12-14

- First developer preview: menu-bar screenshots and H.264 recording of a region, window or display; native settings; global shortcuts; verified staged saves.
