# SnapShadows · ShadowCode Product Excellence Score

[Follow-up](CRUCIBLE_2026-12-17_R13.md) · All 18 scripted opens of a saved image passed. The median for 15 renamed-file opens was 157.1 ms including polling. Human first-use and returning trials remain pending.

**Hypothesis** — How short is the path from capture to an edited, shareable result?

Baseline dcc461d to build 17 on Apple silicon, macOS 27.2.1. [Round 13 evidence](CRUCIBLE_2026-12-17_R13.md).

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
| Reliability | 15 | 12 | Round 12 early-end handling | 12 | Warning on flat audio progress, no new recovery guarantee |
| Performance | 15 | 5 | Round 12 cadence measurements | 5 | Short silent probe and menu timings, unmatched workloads |
| Visual craftsmanship | 10 | pending | | pending | |
| Distinctive value | 10 | pending | | pending | |
| Accessibility | 5 | 1 | Round 12 named controls | 1 | Automated presses and Escape only, spoken output pending |

## Review record

- Engineering, failure tests and performance — see the linked review. No complete product total.
- Product design, native fit and accessibility — pending
- First use with clean settings and a returning user — pending
- Reference on 17 December 2026 — [CleanShot X](https://cleanshot.com/features), restoring a dismissed saved capture. Direct user trials remain pending.
- Security or data-loss blockers and distribution checks — pending
- Do not end audio automatically on a counter pause. Check a hidden window with silence and a physical microphone before revising the warning threshold.
