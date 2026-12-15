# SnapShadows · ShadowCode Product Excellence Score

**Hypothesis** — How short is the path from capture to an edited, shareable result?

9b32faf → c5839c5 · Apple silicon · macOS 27.2.1 · 15 December 2026. One reviewer, generated 300 × 188 PNG, one final live export comparison. [Prior observations](PRODUCT_EXCELLENCE.md) and [test report](../docs/ENGINEERING-0.2.3.md). Job timings and independent participant trials remain pending.

## Five workflows

Use the same starting state and success condition across revisions. Record completion, actions, context switches, elapsed time, mistakes and recovery in each cell or linked run log.

| Task | New before | New after | Returning before | Returning after |
| --- | --- | --- | --- | --- |
| Complete a first capture with permissions | Clean consent pending | Isolated app only, consent pending | Previously tested denial | No live permission change |
| Capture a window without changing focus | Picker focus pending | Synthetic window only | Picker focus pending | Probe decoded six movies, focus pending |
| Edit a region capture | Open Recent and Crop | Fresh-user discovery pending | One drag, keyboard corrections | Draw, resize and move in three drags, zero switches |
| Send the result to a local test destination | Private pasteboard PNG | Private board tests only | Copy, separate app for file save | One ⌘S after selection, 8,239 pixels matched, zero switches |
| Cancel sharing and retrieve the original | Dismiss picker, selection retained | Fresh picker pending | Escape restored original | Source checksum retained after save, picker retry pending |

## Evidence and points

Feature count earns 0 points. Give each score a reason and a reproducible reference.

| Category | Cap | Before | Before evidence | After | After evidence |
| --- | ---: | ---: | --- | ---: | --- |
| Workflow efficiency | 25 | 20 | Direct drag and share, file handoff still required | 21 | One shortcut to a separate PNG, focus and consent timing open |
| Usability | 20 | 17 | Visible Crop and dimensions | 18 | Handles show where to resize and Done exits, compact symbols need discovery |
| Reliability | 15 | 12 | 49 tests and unchanged original | 13 | 56 tests, clipboard ordering and pixel comparison, audio pending |
| Performance | 15 | 11 | 48.85 ms Recent model median | 12 | 3.17 ms median, first launch slower in one sample, see PERFORMANCE_BASELINE.md |
| Visual craftsmanship | 10 | 8 | Compact and wide renders in previous review | 8 | Two new crop renders and native cursors, no measured contrast comparison |
| Distinctive value | 10 | 7 | Temporary crop without app switch | 7 | Same selection supports local file export, competitive advantage unproven |
| Accessibility | 5 | 4 | Keyboard and spoken pixel values | 4 | Keyboard save and existing adjustments, VoiceOver session pending |

## Review record

- Engineering, failure tests and performance — See engineering report and [measurements](PERFORMANCE_BASELINE.md).
- Product design, native fit and accessibility — Compare light and dark captures in the report. Small controls need assistive review.
- First use with clean settings and a returning user — Isolated preferences and repeated launches only. No clean account or human panel.
- Alternative, comparable task, source and date — Shottr editor selection, [previous source review](PRODUCT_EXCELLENCE.md#competitive-evidence), 15 December 2026. No direct timing comparison.
- Security or data-loss blockers and distribution checks — No confirmed release blocker involving lost files. Auto-copy may retain the full image. Notarization and clean Mac checks outstanding.
- Biggest remaining friction, discarded approach and next experiment — Test picker focus through first paste. Duplicate layouts saved stale selections. Retain one shared action set.

Reviewer judgment **79 → 83 / 100**. The separate engineering rubric has different weights.
