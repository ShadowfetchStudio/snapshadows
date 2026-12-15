# SnapShadows · ShadowCode Product Excellence Score

**Hypothesis** — How short is the path from capture to an edited, shareable result?

Reference revision `e6eabd4` · [Interface review](../docs/DESIGN_REVIEW.md) and [verification](../docs/VERIFICATION.md). Confirm the baseline at the start of each review.

Use a disposable window with a known target. Count permission prompts separately from repeat captures. Verify that edits appear in the output, that cancellation keeps the original and that no other window appears in the result. Record any editing handoff required.

Baseline 33b210d, Apple silicon, macOS 27.2.1, Xcode 27.1. One baseline XCTest run, 46 passed in 9.39 s. Synthetic 1600 × 1000 screenshot. Ratings are engineering judgments, not user-study results.

## Five workflows

Use the same starting state and success condition across revisions. Record completion, actions, context switches, elapsed time, mistakes and recovery in each cell or linked run log.

| Task | New before | New after | Returning before | Returning after |
| --- | --- | --- | --- | --- |
| Complete a first capture with permissions | Clean consent pending | Fresh app profile, existing host access | Previously checked denial | No access change tested |
| Capture a window without changing focus | Picker pending | Probe window isolated, focus unmeasured | Picker pending | Same probe limitation |
| Edit a region capture | External editor required | Open recent, Crop, adjust | External editor required | Drag once from fitted preview |
| Send the result to a local test destination | Whole file only in app | PNG on private pasteboard | No crop action | Same test, cancellation preserved board |
| Cancel sharing and retrieve the original | Whole-file Share only | Dismiss picker, selection retained | No selection to recover | Escape restores original, checksum matches |

## Evidence and points

Feature count earns 0 points. Give each score a reason and a reproducible reference.

| Category | Cap | Before | Before evidence | After | After evidence |
| --- | ---: | ---: | --- | ---: | --- |
| Workflow efficiency | 25 | 15 | PreviewWindow.swift requires an external editor for a crop | 20 | Two actions from fitted preview to crop and open sharing, no app switch. Picker path still unmeasured |
| Usability | 20 | 15 | Clear Copy and Finder actions, no in-app selection | 17 | Visible Crop action and dimensions, direct drag also works. First-use study pending |
| Reliability | 15 | 12 | 46 tests pass. Live consent and audio remain open | 12 | 49 tests and original hash unchanged. External receivers untested |
| Performance | 15 | 11 | Prior measured scan 5 ms, variable recording rates in VERIFICATION.md | 11 | 20 synthetic encodes in 37.8 ms. No matched launch or energy comparison |
| Visual craftsmanship | 10 | 8 | Preview renders at 578 and 920 points in DESIGN_REVIEW.md | 8 | Compact and regular renders show consistent footer. No numerical contrast audit |
| Distinctive value | 10 | 5 | Quick review saves navigation but editing breaks the flow | 7 | Local transient selection without saving another file. Competitors also crop |
| Accessibility | 5 | 3 | AX menu labels pass. End-to-end VoiceOver untested | 4 | Verified image role, pixel values, arrow movement, resize and Escape. VoiceOver pending |

## Review record · 2026-12-15

**69 → 79 out of 100.** Candidate 012f67d, 0.2.2 build 5. The remaining friction is the system picker and unverified delivery to another app. Counts describe observed controls and code paths. No human completion times or willingness-to-pay data were collected. Baseline behavior comes from source and tests. The new and returning columns distinguish profile setup, not different human participants.

### Engineering

Ran scripts/test.sh with the render directory enabled. Baseline 46 passed. Final 49 passed in 12.65 seconds with 43 renders. CropTests checks letterboxing, reverse drags, keyboard bounds, every pixel of a green quadrant surrounded by red, PNG-only clipboard output, cancellation and unchanged source bytes. A solid 1600 × 1000 fixture produced twenty 800 × 500 PNGs in 37.8 ms in Debug. Detailed imagery can cost more. No encoder runs during dragging. The app keeps the original URL out of the crop transfer representation. The original file and any earlier automatic clipboard copy still exist. Cropping is not secure redaction.

The generated-window check verified a 300 × 188 marker crop and five silent movies. All five passed timestamp and full decode checks in scripts/verify-movies.sh. Short 1080p runs measured 29.1 and 53.9 nominal fps. The Release build passed strict signature verification on Apple silicon and includes an Intel slice. No new dependencies or license changes. Developer ID signing and notarization remain open.

### Product and design

[Compact light](../docs/images/crop-light.png) · [Dark](../docs/images/crop-dark.png) · [Prior preview](../docs/images/preview-width-920.png)

The first implementation required a separate click on Crop. Letting the user drag directly removed that step. The explicit button remains for discovery and keyboard use. In crop mode, only the selection can be exported through the footer. Retaining the full-file sharing button beside it would invite mistakes. The initial accessibility tree exposed the selection as unknown. The final build reports an image with dimensions and origin.

### First use and repeat use

One reviewer performed three distinct checks, without independent human participants. An isolated Release copy used a separate bundle ID and a disposable folder containing only a generated PNG. First opening Recent required reopening a dismissed panel once. On retry, Crop selected 150 × 94 pixels. Right and Option-Down moved and resized it by one pixel. Escape restored 300 × 188. A direct drag selected 43 × 44. Share Crop opened the macOS picker, and dismissing it kept the same selection. No message was sent. On relaunch, Command-K focused the crop and Shift-Left moved its origin from 75 to 65 after focus settled. The source SHA-256 matched after both sessions. First-loop marks were 625 and 1165 ms for separately re-signed test copies. This is insufficient for a startup comparison.

Next, measure complete capture-to-paste time on a clean account and inspect a received PNG in a local destination. Check VoiceOver, actual system consent, picker focus, memory under repeated Retina crops and energy under load. Avoid declaring distribution readiness from the score.

### Competitive evidence

Reviewed 2026-12-15. These are published workflows and individual reports, not direct competitor benchmarks.

- [CleanShot X](https://cleanshot.com/features) makes post-capture actions available in an overlay and allows reopening it. [TechRadar’s review](https://www.techradar.com/reviews/cleanshot-x-for-mac-review) also calls out the overlay. Recovery from accidental dismissal matters. SnapShadows can reopen saved captures in Recent, but temporary captures have different recovery limits.
- [Shottr’s guide](https://shottr.cc/kb/scrollingcapture) describes selecting the desired portion in its editor. [Its shortcut guidance](https://shottr.cc/kb/shortcuts) highlights local keyboard control. In SnapShadows the fitted screenshot itself accepts a drag.
- [A Mac user’s workflow discussion](https://www.reddit.com/r/macapps/comments/1inmmu1) describes repeated switching to Preview before copying annotations. This motivated testing a smaller, frequent edit. Crop covers extraction only. Annotations still require a different tool.

## Change note · capture on mouse release · 2026-12-15 (branch improve/first-batch)

No new score. This is a workflow change recorded for the next review; every category stays at the previous judgment until measured.

- Workflow efficiency (pending measurement): by code path, a region screenshot drops from drag → Return/double-click/Capture to drag → release, one action fewer per capture for returning users. This matches the published defaults of ⌘⇧4, CleanShot X and Shottr. No human timing was taken.
- Usability (pending): adjusting first now needs Shift during the drag, or the General setting turned off. The empty overlay says "Drag to capture a region · Hold Shift to adjust first" and the accessibility help says the same. Discoverability for people used to the confirm step is untested.
- Reliability: the decision is a pure function (`SelectionRelease.decide`) with tests for tiny/accidental selections, Shift, the setting, recordings, move/resize and Space-centered selections. Not exercised by hand in the GUI.
- Engineering: CI added (`.github/workflows/ci.yml`), not yet run on GitHub.
