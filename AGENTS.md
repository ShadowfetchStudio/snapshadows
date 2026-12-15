# SnapShadows agent notes

- Read `.ai-learning/` first (start with SESSION_HANDOFF.md and KNOWN_ISSUES.md), then update it with verified findings at the end of a session. Never store credentials or captured media there.
- Build and test: `./scripts/test.sh`, `./scripts/build.sh`, and in a GUI session `./scripts/check-capture.sh`. Report only results you actually ran.
- After changing source membership or target settings, run `xcodegen generate` and commit `project.yml` with the generated project.
- Never delete user captures or `.partial` files. Keep macOS 15.0 as the deployment target and avoid third-party dependencies without a documented reason.
