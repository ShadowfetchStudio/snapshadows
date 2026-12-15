# Learnings

- `Task.sleep(for:)` uses `ContinuousClock`, which keeps counting through system sleep. Watchdogs that should measure awake work time must pass `clock: .suspending`. (Cycle 1)
- `SCRecordingOutput` on this Mac produces nominal 25–29 fps for a 30 fps cap with a constantly animating source; frame delivery is variable-rate. Verify timestamps with `-fps_mode passthrough -enc_time_base demux` or the null muxer can collapse distinct timestamps.
- The live probe (`scripts/check-capture.sh`) needs a logged-in GUI session and screen-recording permission for the terminal host; it does not touch user windows or audio.
- `xcodebuild test` prints `com.apple.linkd.autoShortcut` connection errors in this environment; they are harmless noise, not test failures.
- Swift Testing is not used; XCTest only. Interface renders are stored as XCTest attachments.
