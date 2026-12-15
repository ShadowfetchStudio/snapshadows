# SnapShadows · ShadowCode Product Excellence Score

**Hypothesis** — How short is the path from capture to an edited, shareable result?

Reference revision `e6eabd4` · [Interface review](../docs/DESIGN_REVIEW.md) and [verification](../docs/VERIFICATION.md). Confirm the baseline at the start of each review.

Use a disposable window with a known target. Count permission prompts separately from repeat captures. Verify that edits appear in the output, that cancellation keeps the original and that no other window appears in the result. Record any editing handoff required.

Baseline 33b210d, Apple silicon, macOS 27.2.1, Xcode 27.1. One baseline XCTest run, 46 passed in 9.39 s. Synthetic 1600 × 1000 screenshot. Ratings are engineering judgments, not user-study results.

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
| Workflow efficiency | 25 | 15 | PreviewWindow.swift requires an external editor for a crop | pending | |
| Usability | 20 | 15 | Clear Copy and Finder actions, no in-app selection | pending | |
| Reliability | 15 | 12 | 46 tests pass. Live consent and audio remain open | pending | |
| Performance | 15 | 11 | Prior measured scan 5 ms, variable recording rates in VERIFICATION.md | pending | |
| Visual craftsmanship | 10 | 8 | Preview renders at 578 and 920 points in DESIGN_REVIEW.md | pending | |
| Distinctive value | 10 | 5 | Quick review saves navigation but editing breaks the flow | pending | |
| Accessibility | 5 | 3 | AX menu labels pass. End-to-end VoiceOver untested | pending | |

## Review record

- Engineering, failure tests and performance — pending
- Product design, native fit and accessibility — pending
- First use with clean settings and a returning user — pending
- Alternative, comparable task, source and date — pending
- Security or data-loss blockers and distribution checks — pending
- Biggest remaining friction, discarded approach and next experiment — pending
