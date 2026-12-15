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

## Cycle 2 baseline (7e655ae + launch marks only), 2026-12-15

Method: Release build copied to the scratch folder with a perf-test bundle ID (`studio.shadowfetch.snapshadows.perftest`, so the owner's preferences are untouched), launched with `SNAPSHADOWS_LAUNCH_LOG=1`. The app prints the time since the kernel's process start at the end of `applicationDidFinishLaunching` and on the first main run-loop turn after it (status item installed). Four launches, the first discarded as a cold-cache warm-up; median of the other three. Idle CPU = CPU time consumed over 10 s, 5 s after launch (`ps -o time`, 10 ms resolution). Memory = `ps -o rss` and `footprint` phys_footprint after 15 s. The owner's own SnapShadows was running at the same time, so the test copy's global shortcuts could not register (same in every run).

| Metric | Runs | Median |
| --- | --- | ---: |
| Launch → first run loop | 160.4, 145.5, 191.2 ms | 160.4 ms |
| Idle CPU | 0.00, 0.00, 0.00 % | 0.00 % |
| RSS | 78.2, 78.1, 78.1 MB | 78.1 MB |
| phys_footprint | 16, 16, 15 MB | 16 MB |

Live probe (`check-capture.sh`), same commit: 1080p 1920×1080 5.027 s 27.48 fps (138 frames by ffprobe), 720p 3.012 s 28.05 fps (85 frames), 480p 3.012 s 28.78 fps (87 frames). The probe's animation ticks every 32 ms (~31 Hz), so it can only show up to ~31 distinct frames per second.

## Cycle 2 after changes (0.2.0, 5bade57-equivalent Release), 2026-12-15

Same method as the cycle 2 baseline above.

| Metric | Baseline (7e655ae) | After (0.2.0) |
| --- | ---: | ---: |
| Launch → first run loop (median of 3) | 160.4 ms (160.4, 145.5, 191.2) | 121.2 ms (117.8, 121.2, 133.2) |
| Idle CPU over 10 s | 0.00 % | 0.00–0.10 % (10 ms of CPU in 2 of 3 runs; at the 10 ms measurement resolution) |
| RSS | 78.1 MB | 70.7–75.3 MB |
| phys_footprint | 16 MB | 16 MB |

No regression. The launch difference is within the run-to-run spread on a shared machine (other agents were building), so treat it as "unchanged", not as a speed-up. Live probe numbers are in docs/VERIFICATION.md ("Cycle 2 live capture"): 1080p30 29.3 fps, 1080p60 54.2 fps, one minute at 1080p30 29.0 fps.

## Cycle 3 · 0.2.1

Optimized Swift harness, 1,500 unrelated PNG filenames and five legacy captures in a temporary folder. Discarded the first run. Baseline two listings took 7, 6, 7, 7, 7, 6, 7 ms. Combined history took 5 ms in each of seven warm runs, with five results in both cases. These are integer milliseconds of scan time, excluding the 45 ms refresh coalescing delay. See docs/VERIFICATION.md for the two 60-second runs and frame-rate variance.

## 0.2.3 · 15 December 2026

9b32faf → c5839c5, Apple silicon, macOS 27.2.1, Xcode 27.1. See [workload and caveats](../docs/ENGINEERING-0.2.3.md).

| Measurement | Before | After |
| --- | ---: | ---: |
| Recent model update after known write, median of ten, ms | 48.85 | 3.17 |
| Encode 20 uniform 800 × 500 PNGs, ms | 35.60 | 34.52 |
| Mixed directory, three warm batch medians, ms | 9.91 / 10.19 / 8.59 | 8.65 / 9.12 / 9.34 |
| First launch sample, ms | 257.5 | 387.7 |
| Three warm launches, ms | 137.1 / 123.2 / 129.7 | 123.7 / 129.3 / 126.5 |
| Warm median resident size at 3 s, KiB | 78,352 | 78,480 |
| Resident size at 13 s, first trial then repeat, KiB | 57,424 / 78,304 | 77,472 / 78,288 |
| Repeat physical footprint, MB | 16 | 16 |

Recent used Debug polling every 2 ms to compare the previous 45 ms debounce with immediate refresh in the same harness. The 93.5% reduction measures model publication only. Keep coalescing activation events. Directory batches used 15 optimized scans each with 1,500 unrelated files and two legacy captures. The scan ranges overlap. Treat PNG and scan differences as inconclusive.

Release copies had isolated identities, ad hoc signatures, welcome skipped and a synthetic folder. Timing ends at the first run loop. No cold cache control. First launch took 130.2 ms longer once. Repeat with randomized fresh installations before attributing a regression. Warm medians differed by 3.2 ms. The initial 13 s RSS gap did not repeat. Process CPU time rose by at most 0.01 s between 3 and 13 s in these samples. This short check cannot establish leak freedom or energy cost. Profile longer Retina sessions, GPU and energy separately.
