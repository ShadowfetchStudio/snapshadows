# SnapShadows agent notes

- Read `.ai-learning/` first (start with SESSION_HANDOFF.md and KNOWN_ISSUES.md), then update it with verified findings at the end of a session. Never store credentials or captured media there.
- Build and test: `./scripts/test.sh`, `./scripts/build.sh`, and in a GUI session `./scripts/check-capture.sh`. Report only results you actually ran.
- After changing source membership or target settings, run `xcodegen generate` and commit `project.yml` with the generated project.
- Never delete user captures or `.partial` files. Keep macOS 15.0 as the deployment target and avoid third-party dependencies without a documented reason.

## ShadowCode Product Excellence Score

For product reviews and substantial workflow changes, use the [100-point scorecard](.ai-learning/PRODUCT_EXCELLENCE.md). Preserve prior reviews. Record a baseline and repeat the five jobs for first-time and returning users. Cite evidence for each judgment. Keep untested areas pending and never rescale a partial score. Feature count earns zero. Serious security or data-loss issues block release at any score.
