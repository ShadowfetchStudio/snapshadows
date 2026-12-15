# Session handoff

**2026-12-15, Claude Code, cycle 1.** Audited the full source (3.8k lines), reproduced the 28-test baseline and the live capture probe, then:
- fixed recorder watchdogs to use the suspending clock so a stop at system sleep does not time out on wake;
- added a panel notice listing leftover `SnapShadows-<UUID>.partial.*` files from interrupted sessions, with Show in Finder (never deletes);
- added 2 tests (30 total), the `.ai-learning` directory, AGENTS.md/CLAUDE.md and CHANGELOG.md.

Next: see IMPROVEMENT_BACKLOG.md items 2–5. Do not claim production readiness until the open manual checks in docs/VERIFICATION.md are done.

**2026-12-15, Claude Code, release prep 0.1.1 (build 2).** Version bumped in project.yml and regenerated with XcodeGen; CHANGELOG Unreleased became 0.1.1; README gained a First launch section. `./scripts/test.sh`: 30 tests, 0 failures. Release build re-signed outside the repo with the Apple Development identity (team MJ53Q33F9P, hardened runtime, audio-input entitlement); universal x86_64+arm64. Not notarized: `spctl -a -vv` rejects it as expected. Local package only, nothing pushed or published. `dist/SnapShadows.app` is still the ad-hoc build from `build.sh`.

**2026-12-15, Claude Code, cycle 2 flagship (0.2.0, build 3).** Baseline 30 tests → 44 tests, all passing; Release 0 warnings and warnings are now errors. Added the floating quick-review card, after-capture choice (save / save + copy / clipboard only with later Save), PNG/JPEG/HEIC, file name patterns, recent captures (panel + File → Open Recent), Native resolution, 60 fps (queue depth 8), click highlighting, SF Symbol status item, permission onboarding card, full main menu, settings migration, size-based finalization watchdog, Quit-during-shutdown fix, `scripts/install.sh`, opt-in launch timing. Live probe re-run (incl. 60 s 1080p30 and 60 fps), see docs/VERIFICATION.md. Renders: TEST_RUNNER_SNAP_RENDER_DIR.

Next: IMPROVEMENT_BACKLOG items 1–3. The new UI flows have only been verified through tests and offscreen renders; do the hands-on pass before calling them done.

2026-12-15 cycle 3. 0.2.1 (4) built, signed and installed locally over 0.2.0. Rollback and preference export remain in ignored dist/rollback. Do not publish that directory. See docs/DESIGN_REVIEW.md and docs/VERIFICATION.md. Next check the system picker, audio sync and long recordings under load. Screen access was off during installed UI checks.

2026-12-15 · 0.2.2 build 5 candidate 012f67d. See PRODUCT_EXCELLENCE.md for three checks, measurements and gaps. No rollback copies retained. The 0.2.1 release does not include selection export.

## 0.2.3 (6) · 15 December 2026

Local candidate c5839c5. [Engineering report](../docs/ENGINEERING-0.2.3.md) and [workspace review](REVIEW-0.2.3.md). No public release or system install this cycle. Next reproduce the first-launch delta, then test fresh consent, window focus and actual paste on a clean account. Preserve recovery files and never assume a crop removes a previously copied original.
