# Session handoff

**2026-12-15, Claude Code, cycle 1.** Audited the full source (3.8k lines), reproduced the 28-test baseline and the live capture probe, then:
- fixed recorder watchdogs to use the suspending clock so a stop at system sleep does not time out on wake;
- added a panel notice listing leftover `SnapShadows-<UUID>.partial.*` files from interrupted sessions, with Show in Finder (never deletes);
- added 2 tests (30 total), the `.ai-learning` directory, AGENTS.md/CLAUDE.md and CHANGELOG.md.

Next: see IMPROVEMENT_BACKLOG.md items 2–5. Do not claim production readiness until the open manual checks in docs/VERIFICATION.md are done.

**2026-12-15, Claude Code, release prep 0.1.1 (build 2).** Version bumped in project.yml and regenerated with XcodeGen; CHANGELOG Unreleased became 0.1.1; README gained a First launch section. `./scripts/test.sh`: 30 tests, 0 failures. Release build re-signed outside the repo with the Apple Development identity (team MJ53Q33F9P, hardened runtime, audio-input entitlement); universal x86_64+arm64. Not notarized: `spctl -a -vv` rejects it as expected. Local package only, nothing pushed or published. `dist/SnapShadows.app` is still the ad-hoc build from `build.sh`.
