# Performance baseline

Machine: Apple silicon, macOS 27.2, Xcode 27.1. Probe window 1920 × 1080 points at 1×, constantly animating, no audio.

| Date | Run | Preset | Dimensions | Duration | Nominal fps | Bytes |
| --- | --- | --- | --- | ---: | ---: | ---: |
| 2026-12-15 | baseline (1d083fa) | 1080p | 1920×1080 | 5.042 s | 27.92 | 440,592 |
| 2026-12-15 | baseline | 720p | 1280×720 | 3.008 s | 29.04 | 123,000 |
| 2026-12-15 | baseline | 480p | 854×480 | 3.008 s | 29.31 | 83,507 |
| 2026-12-15 | cycle 1 | 1080p | 1920×1080 | 5.028 s | 28.08 | 439,949 |
| 2026-12-15 | cycle 1 | 720p | 1280×720 | 3.007 s | 28.05 | 123,160 |
| 2026-12-15 | cycle 1 | 480p | 854×480 | 3.028 s | 25.38 | 75,339 |

Nominal fps varies run to run with screen activity (25–29 observed); cycle 1 did not change the media pipeline. Launch time, CPU, memory and energy during recording have not been measured yet.
