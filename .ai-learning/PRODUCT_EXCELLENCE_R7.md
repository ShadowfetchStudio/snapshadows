# SnapShadows · ShadowCode Product Excellence Score

**Hypothesis** — How short is the path from capture to an edited, shareable result?

Baseline `87b53c6` to 0.3.1 build 11. [Measurements and limitations](CRUCIBLE_2026-12-17_R7.md).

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
| Reliability | 15 | 8 | Round 6 baseline | 8 | Build 11 warns about low startup storage before recording. The long capture still stopped early after 1050.792 seconds. |
| Performance | 15 | 4 | Prior launch samples | 4 | No matched improvement established |
| Visual craftsmanship | 10 | pending | | pending | |
| Distinctive value | 10 | pending | | pending | |
| Accessibility | 5 | 1 | Named controls | 1 | Repeated AX checks, full keyboard and speech pending |

## Review record

[CleanShot X](https://cleanshot.com/features) keeps capture and follow-up actions close together with window recording and a Quick Access Overlay. SnapShadows places the storage warning directly by the capture choices, without another settings step. A timed comparison remains pending.

- Engineering evidence comes from [round 7](CRUCIBLE_2026-12-17_R7.md). Long recording and intermittent menu visibility remain blocked. The advisory cannot prevent a system storage interruption.
- Design sample covers one repeated interaction. Test keyboard invocation and focus restoration separately.
- Clean-account and returning-user timing for all five jobs, appearance review and comparative evidence remain pending. The product score stays partial.
