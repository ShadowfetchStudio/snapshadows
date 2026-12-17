# SnapShadows · ShadowCode Product Excellence Score

**Hypothesis** — How short is the path from capture to an edited, shareable result?

Baseline `ceed756` to 0.3.1 build 10. [Measurements and limitations](CRUCIBLE_2026-12-17_R6.md).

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
| Reliability | 15 | 8 | Round 5 baseline | 8 | All 100 rapid recording cycles saved a movie. macOS stopped all three longer recordings early with a low-storage warning. |
| Performance | 15 | 4 | Prior launch samples | 4 | No matched improvement established |
| Visual craftsmanship | 10 | pending | | pending | |
| Distinctive value | 10 | pending | | pending | |
| Accessibility | 5 | 1 | Named controls | 1 | Repeated AX checks, full keyboard and speech pending |

## Review record

- Engineering evidence comes from [round 6](CRUCIBLE_2026-12-17_R6.md). Long capture remains blocked. macOS may interrupt recording even when the chosen destination has ample space.
- Design sample covers one repeated interaction. Test keyboard invocation and focus restoration separately.
- Clean-account and returning-user timing for all five jobs, appearance review and comparative evidence remain pending. The product score stays partial.
