# SnapShadows · ShadowCode Product Excellence Score

**Hypothesis** — How short is the path from capture to an edited, shareable result?

Baseline `dcad96f` to 0.3.1 build 15. [Measurements and limitations](CRUCIBLE_2026-12-17_R11.md).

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
| Reliability | 15 | 10 | Round 10 baseline | 11 | Silent recording now checks for a stalled capture service and preserves usable footage when callbacks stop. The menu panel ignores stale mouse and keyboard events from an earlier opening. |
| Performance | 15 | 4 | Prior launch samples | 4 | No matched improvement established |
| Visual craftsmanship | 10 | pending | | pending | |
| Distinctive value | 10 | pending | | pending | |
| Accessibility | 5 | 1 | Named controls | 1 | Repeated AX checks, full keyboard and speech pending |

## Review record

[CleanShot X](https://cleanshot.com/features) keeps capture and follow-up actions close together with window recording and a Quick Access Overlay. SnapShadows places the storage warning directly by the capture choices, without another settings step. After a short still pause it no longer asks the person to check a recording that has nothing missing. A timed comparison remains pending.

- Engineering evidence comes from [Round 11](CRUCIBLE_2026-12-17_R11.md). Recovery cannot reconstruct lost frames. Sources that omit idle notifications could trigger a false stop. Real display changes, microphone and system audio, VoiceOver and physical menu clicks remain open.
- No new design sample ran this round. Test keyboard invocation and focus restoration separately.
- Clean-account and returning-user timing for all five jobs, appearance review and comparative evidence remain pending. The product score stays partial.
