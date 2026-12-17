# SnapShadows · ShadowCode Product Excellence Score

**Hypothesis** — How short is the path from capture to an edited, shareable result?

Baseline `c059ab9` to 0.3.1 build 16. [Measurements and limitations](CRUCIBLE_2026-12-17_R12.md).

## Five workflows

Use the same starting state and success condition across revisions. Record completion, actions, context switches, elapsed time, mistakes and recovery in each cell or linked run log.

| Task | New before | New after | Returning before | Returning after |
| --- | --- | --- | --- | --- |
| Complete a first capture with permissions | pending | pending | pending | pending |
| Capture a window without changing focus | pending | pending | pending | pending |
| Edit a region capture | pending | pending | pending | pending |
| Send the result to a local test destination | pending | pending | pending | pending |
| Cancel sharing and retrieve the original | pending | pending | pending | pending |

## Evidence and points

Feature count earns 0 points. Give each score a reason and a reproducible reference.

| Category | Cap | Before | Before evidence | After | After evidence |
| --- | ---: | ---: | --- | ---: | --- |
| Workflow efficiency | 25 | pending | | pending | |
| Usability | 20 | pending | | pending | |
| Reliability | 15 | 11 | Round 11 baseline | 12 | A recording with audio that macOS ends early now says so. Hiding the app or the recorded window no longer stops a silent recording. Own-tone audio stayed in sync within the video frame step over 374 s. |
| Performance | 15 | 4 | Round 11 baseline | 5 | Silent 60 fps averaged 55.1 to 56.4 fps before and 59.97 to 60.00 after, three runs each. Menu opening has a 63 ms median and a screenshot has a 203 ms median to a saved file. |
| Visual craftsmanship | 10 | pending | | pending | |
| Distinctive value | 10 | pending | | pending | |
| Accessibility | 5 | 1 | Named controls | 1 | Repeated AX checks, full keyboard and speech pending |

## Review record

[CleanShot X](https://cleanshot.com/features) keeps capture and follow-up actions close together with window recording and a Quick Access Overlay. A person who hides the recorded app now keeps the recording running instead of finding it ended. When macOS cuts a recording with sound short, the result says so instead of looking complete. The 160 ms wait before a screenshot is most of its 203 ms path to a saved file. It stays because it keeps picker panels out of the image. A timed comparison remains pending.

- Engineering evidence comes from [Round 12](CRUCIBLE_2026-12-17_R12.md). macOS can still end a recording under startup-disk pressure. Audio recordings have no stall check or reconnect. A full 10-minute audio run, the microphone, other applications' sound, VoiceOver and physical menu clicks remain open.
- Menu timing used Accessibility presses on an isolated copy, not physical clicks. Test keyboard invocation and focus restoration separately.
- Clean-account and returning-user timing for all five jobs, appearance review and comparative evidence remain pending. The product score stays partial.
