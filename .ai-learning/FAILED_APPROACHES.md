# Failed or rejected approaches

- Automating the system window picker (SCContentSharingPicker) via accessibility timed out in earlier sessions. Use the WindowProbe executable with a known window ID for media-path checks instead.
- A custom AVAssetWriter backend was considered and deferred: it would take ownership of synchronization and backpressure without a demonstrated requirement (bitrate, separate tracks, pause).
