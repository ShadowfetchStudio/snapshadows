# Performance baseline

**[Round 13 · Build 17 recording and Recent](CRUCIBLE_2026-12-17_R13.md)** · At one minute the harness footprint was 61.2 MB. Minutes 2–30 ranged from 46.3 to 46.8 MB and ended at 46.5 MB. The harness used 48.09 CPU seconds. Finalization and initial verification took 199 ms. Video p95 interval was 40 ms. Mean audio offset was −29.5 ms, ranging from −61.7 to −3.3 ms. The drift estimate was +0.025 ms/min. The concurrent workloads differed from the ten-minute baseline, so the numbers do not isolate the cost of the progress warning.

**Round 12 · 0.3.1 build 16** · [Review](CRUCIBLE_2026-12-17_R12.md). Silent 1080p60 averaged 55.13, 56.16 and 56.38 fps before and 60.00, 59.98 and 59.97 fps after, at about 0.45 s more replayd CPU per minute. 1080p30 stayed at 28.3 to 29.2 fps. A screenshot reached a saved PNG in 202 to 204 ms at the median, 160 ms of it a deliberate wait. The isolated menu opened in 63 ms at the median. Own-tone audio drifted 0.75 ms per minute over 374 s.

**Round 11 · 0.3.1 build 15** · [Review](CRUCIBLE_2026-12-17_R11.md). The generated moving window produced 26057 frames over 905.125 seconds at 1080p30. Independent decoding found 1 intervals over half a second and a maximum interval of 0.6667 seconds. A real interruption produced a warning and one 667 ms gap. This endurance build predates extraction of the timeout thresholds into a tested helper. The final 30-second run decoded 864 frames with a maximum interval of 38.3 ms. The 100-cycle start and stop probe used the endurance build. Its slowest Stop took 141 ms.

**Round 10 · 0.3.1 build 14** · [Review](CRUCIBLE_2026-12-17_R10.md). Over four alternating runs of 200,000 generated idle callbacks, the recorder callback took a median of 23.2 and 30.8 ns per call before and 681.5 and 687.3 ns after, about 20 microseconds a second at 30 callbacks per second. End-to-end recording CPU time had a median of 0.205 seconds before and 0.208 seconds after across six trials each. During a 30-second still phase ScreenCaptureKit sent 855 idle callbacks and 2 complete frames, with no silence longer than 43 ms.

**Round 9 · 0.3.1 build 13** · [Review](CRUCIBLE_2026-12-17_R9.md). Two simultaneous ten-minute generated 1080p30 captures had callback gaps of 3.411 and 3.119 seconds with zero writer rejections at the gaps. The standard setting used 15.88 CPU seconds and the uncapped experiment used 22.79. Both movies decoded fully but still showed 3.282 and 3.100 second gaps. Retain the standard setting. Six short moving trials passed, including 868 frames over 30 seconds with a 46.7 ms maximum interval. The nominal 60 fps trial reached 54.62 fps.

**Round 8 · 0.3.1 build 12** · [Review](CRUCIBLE_2026-12-17_R8.md). The five short motion presets passed. On the first 30-minute run AVFoundation and FFmpeg decoded 48,985 frames. Duration was 1,800.038 seconds. The motion check failed with 46 gaps over half a second and a 4.177-second maximum. The source itself paused for 2.079 seconds and 21,922 draws were occluded.

After reconnect support the 1080p30 texture run showed 47283 frames over 1800.428 s, 76 gaps over 0.5 s and a maximum interval of 4.205 s. At 26.26 fps the second long recording had one repeated visual counter and no unreadable counters. Startup took 339 ms and finalization with verification took 104 ms. The final footprint was 46.5 MiB. After the timeout cleanup change the five-minute verification showed 8779 frames over 302.052 s, 0 gaps over 0.5 s and a maximum interval of 0.05 s. Each run used generated windows only. Frame times increased in the independent decode.

An instrumented 121-second run delivered 3,228 frames and the writer rejected zero. Four delivery stalls reached 3.69 seconds. Separate scheduling trials appeared to favor higher timer precision, but simultaneous five-minute capture saw maxima of 4201.67 ms with the [latency-critical option](https://developer.apple.com/documentation/foundation/processinfo/activityoptions) and 4205.00 ms by default. The paired runs averaged 25.32 and 25.31 fps respectively with no writer rejections. Default scheduling remains in place.

**Round 7 · 0.3.1 build 11** · [Review](CRUCIBLE_2026-12-17_R7.md). Five short recording presets had maximum intervals below 39 ms. The interrupted 1080p30 run had a 78.4 ms maximum source draw gap, zero occluded draws and a 101.7 ms maximum video gap. The first six popover launches missed 0, 0, 0, 26, 0 and 5 expected states respectively. A second series of 240 presses recorded 17 sequence mismatches, 13 unchanged presses and 0 transitions between presses. All 13 unchanged presses occurred while the app reported inactive at sampling time. This association needs a controlled focus test. The probe now reports these separately while retaining the original failing check.

**Round 6 · 0.3.1 build 10** · [Review](CRUCIBLE_2026-12-17_R6.md). Peak draw gaps in the three long attempts were 22.6, 20.7 and 21.5 ms with no occluded draws. The corresponding video gaps were 43.3, 66.7 and 40.0 ms. All 15 short preset trials stayed below 69 ms. The rapid-stop harness saved 100 of 100 recordings, left no staging files and took at most 171 ms to finish a stop. Footprint rose from 36.7 to 43.1 MiB. The isolated menu exposed one named control. A single app process scan reported zero leaks.

**Round 5 · 0.3.1 build 10** · [Review](CRUCIBLE_2026-12-16_R5.md). See the minute samples, app process scans and action timings under Acceleration and Refinement.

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

## Crucible · 16 December 2026

ccc4fcd → f636e8b (no launch-path change). Shared machine; load average beside each row. Details in [CRUCIBLE_2026-12-16.md](CRUCIBLE_2026-12-16.md).

| Measurement | Before | After | Conditions |
| --- | ---: | ---: | --- |
| Launch → first run loop, five interleaved launches, median | 284.2 ms (263–1,418) | 267.3 ms (264–581) | perf.lock, load 19.5–21.3, isolated bundle ID, ad hoc Release copies |
| Idle CPU 5–15 s after launch | 0.00–0.01 s | 0.00 s | same |
| phys_footprint at 15 s | 16 MB | 16 MB | same |
| Recording footprint, 1080p60 hidden-window harness | — | 44.9 MB at 10 s and at 24 min | load 20–25 |
| Recording CPU (harness incl. source rendering) | — | 2.7 % of one core | same |
| Stop → published, 150 churn cycles at 720p60 | — | p50 43 ms, p95 97 ms, max 196 ms | load 22–24 |
| History scan, 10,000 captures + 200 partials | — | median 96 ms | perf.lock, load ≈ 24, external NVMe |
| History scan, 50,000 captures | — | median 659 ms | same |
| 60 min 1080p60 recording | — | footprint 44.9–45.5 MB (+0.36 MB/h), CPU 3.5 % of one core, 3,001–3,373 frames/min while the user was active | nice 10, load 4–31 |
| 30 min 4K60 (3840 × 2160 window) recording | — | footprint 104.5–149.1 MB, CPU 2.5 % of one core, 3,203–3,389 frames/min while the user was active, 2.9 MB/s | heavy.lock, load 4–9 |
| Clean launch of the final candidate (ZIP, fresh HOME) | — | first run loop 329 ms, 16 MB | load 8.2 |

The launch difference is noise (one 1.4 s outlier in the baseline). Frame delivery on this 100 Hz display is ~55 fps at the 60 fps setting. Every long run slowed to 6–30 fps whenever nobody had touched the Mac for about 5 minutes (KNOWN_ISSUES); the per-minute figures above exclude those minutes.
