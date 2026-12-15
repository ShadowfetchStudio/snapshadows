# Engineering review · SnapShadows 0.2.3 (6)

Baseline 9b32faf, candidate c5839c5. Apple silicon, macOS 27.2.1, Xcode 27.1, 15 December 2026. These scores use the engineering initiative weights. They are reviewer judgments, separate from the permanent product scorecard. Feature count contributes nothing.

| Criterion | Cap | Before | After | Evidence and deductions |
| --- | ---: | ---: | ---: | --- |
| Workflow and usability | 20 | 15 | 17 | Direct PNG save and reveal from a selection. No external editor for that job. First-use consent and comprehensive user studies pending. |
| Reliability and correctness | 20 | 14 | 17 | Added stale clipboard, Unicode collision, crop and folder tests. Sampled saved output pixel for pixel. Audio and long-session recovery still open. |
| Performance and efficiency | 15 | 11 | 12 | Faster publication to Recent. No consistent broad scan or startup gain. Energy unmeasured. |
| Engineering and maintainability | 15 | 11 | 12 | Shared clipboard commit check and selection geometry. Safer installer. The AppKit bridge adds maintenance cost. |
| Visual design and craftsmanship | 15 | 12 | 13 | Visible handles, native cursors and adaptive action labels. Small windows still need symbol familiarity. |
| Product usefulness and innovation | 10 | 7 | 8 | Save, copy and share a precise region without altering the source. No comparative study of customer preference. |
| Accessibility | 5 | 4 | 4 | Keyboard adjustments, spoken pixel dimensions, labels and contrast renders. Full VoiceOver testing remains open. |
| **Total** | **100** | **74** | **83** | **+9** |

## Five passes

1. **Discovery and engineering.** Reviewed the app inventory, project configuration, prior decisions and test coverage. Prioritized file preservation, clipboard ordering and the preview handoff. FileNaming limited characters but a 180-family-emoji pattern produced 4,500 UTF-8 bytes. Limit the base to 200 bytes on character boundaries and strip separators at scalar level. Whole-image and cropped copies now check the pasteboard change count and a per-board request token before committing. The independent app may still update the system pasteboard during the final OS write.
2. **Workflow.** Keep the fitted image as the editing surface. Use the existing selection geometry for dragging and resizing. Save uses the existing staged PNG writer, collision protection and capture tag. A full screenshot may already be on the clipboard if auto-copy is enabled. Crop is not a redaction tool. No new runtime packages, analytics, upload service, login or data migration.
3. **Stress and timing.** The baseline passed 49 tests in 9.53 s. The final run passed 56 in 10.26 s and exported 43 renders. New cases include 100 clipboard interleavings on an isolated board, 12 identical Unicode names, 20 successive PNG crops, missing folders, a malformed preference, corrupt files, edge crossing and stale history. The generated-window probe ran during development with unchanged capture and recorder paths. All six silent movies decoded with increasing timestamps. At 1080p the 90.042 s run averaged 28.84 fps at a 30 cap, with 2,597 verified frames. The five-second 60 cap run measured 52.71 fps. Across the entire probe 36 samples about three seconds apart showed peak RSS of 90.5 MiB and mean sampled CPU of 5.8%. This includes rendering the test window and excludes system capture services.
4. **Precision.** Compared [prior editing](images/crop-dark.png), [wide](images/crop-023-dark.png) and [compact](images/crop-023-light.png) controls. Contrast modes, the menu, settings, shortcut labels and quick previews have render coverage. The live window exposed a failed drag despite passing geometry tests. Native pointer tracking now consumes the final mouse-up location too.
5. **Fresh review.** One reviewer retested the workflow with an isolated app identifier and a generated 300 × 188 image. A shortcut saved the initial 43 × 44 rectangle even after the visible selection changed. Replaced duplicate layout alternatives with one action set and read the binding when invoked. Replayed draw, resize to 107 × 77, move to (31, 41), then ⌘S. All 8,239 decoded pixels matched the corresponding region. The original SHA-256 was unchanged. This final interaction used an isolated Debug build. Release compilation, startup and installation were checked separately. No independent human usability study.

## Reproduction and release checks

Run scripts/test.sh with TEST_RUNNER_SNAP_RENDER_DIR set to a writable output folder, then scripts/build.sh. Use PROBE_LONG_SECONDS=90 with scripts/check-capture.sh and pass its generated MOV paths to scripts/verify-movies.sh. The probe only captures its generated window. See [timing notes](../.ai-learning/PERFORMANCE_BASELINE.md).

Tested scripts/install.sh with INSTALL_DIR set to isolated empty and 0.2.1 directories. Rechecked the destination after building. Unrelated folders and symlinks were rejected. An existing .previous marker survived an upgrade. Verified the Apple Development signature, both architectures, SHA-256, ZIP extraction and binary equality. The MIT project uses Apple frameworks and the original SP asset. No public release or replacement of the user's installed app in this pass.

**Release limits.** No Developer ID notarization, clean Mac Gatekeeper test, Intel runtime, two-hour recording, audio sync, full VoiceOver session, mixed-scale hardware, external share delivery, physical disk exhaustion or GPU and energy profile. Repeat consent and share tests on a fresh macOS account before wider distribution. No remote service exists to test for network outages. Unavailable destination tests cover local failures only.
