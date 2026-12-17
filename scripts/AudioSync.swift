// Audio and video sync harness for recordings with system audio. Not part of the app build.
//
// The process plays its own quiet test tone and records only itself through the app's
// CaptureCoordinator, DirectRecorder (SCStream with SCRecordingOutput, as the app uses for audio)
// and MediaStore. The content filter is built from SCShareableContent.currentProcess and includes
// only this process's application, so ScreenCaptureKit takes audio from this process alone.
// The microphone is never opened: a request with Microphone on is refused before capture.
//
// The tone switches between 1 kHz and 1.5 kHz every two seconds on host-clock boundaries.
// A marker cell in the pattern is white during 1 kHz stretches and black during 1.5 kHz, on the
// same boundaries. `analyze-audio` decodes both tracks independently and compares the edges.
//
//   RecordingEndurance audio <folder> <30|60> <seconds> [pause-at pause-for]   (pause-at -1: no tone at all)
//   RecordingEndurance analyze-audio <movie>
//   END_AT=<s> ends the stream without a Stop request, as macOS does under storage pressure.
import AppKit
import AVFoundation
import Darwin
import QuartzCore
@preconcurrency import ScreenCaptureKit

enum HostClock {
    static let scale: Double = {
        var info = mach_timebase_info_data_t()
        mach_timebase_info(&info)
        return Double(info.numer) / Double(info.denom) / 1e9
    }()
    static func seconds(_ ticks: UInt64) -> Double { Double(ticks) * scale }
}

/// A quiet sine from this process only, about 54 dB below full scale.
final class TestTone: @unchecked Sendable {
    static let low = 1000.0, high = 1500.0, period = 2.0
    static let amplitude: Float = 0.002
    let engine = AVAudioEngine()
    let origin: Double
    private var phase = 0.0

    static func isLow(_ elapsed: Double) -> Bool { Int(floor(elapsed / period)) % 2 == 0 }

    init(origin: Double) {
        self.origin = origin
        let rate = engine.outputNode.outputFormat(forBus: 0).sampleRate
        let mono = AVAudioFormat(standardFormatWithSampleRate: rate > 0 ? rate : 48_000, channels: 1)!
        let sampleRate = mono.sampleRate
        let source = AVAudioSourceNode(format: mono) { [unowned self] _, timestamp, count, list in
            let stamp = timestamp.pointee
            let start = stamp.mFlags.contains(.hostTimeValid) ? HostClock.seconds(stamp.mHostTime) : CACurrentMediaTime()
            let buffers = UnsafeMutableAudioBufferListPointer(list)
            for index in 0..<Int(count) {
                let elapsed = start + Double(index) / sampleRate - self.origin
                let frequency = Self.isLow(elapsed) ? Self.low : Self.high
                self.phase += 2 * Double.pi * frequency / sampleRate
                if self.phase > 2 * Double.pi { self.phase -= 2 * Double.pi }
                let value = Float(sin(self.phase)) * Self.amplitude
                for buffer in buffers { buffer.mData?.assumingMemoryBound(to: Float.self)[index] = value }
            }
            return noErr
        }
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: mono)
    }
}

/// Records only this process: its own full-screen pattern window below the desktop picture and its own tone.
@MainActor
private final class OwnProcessTarget: TargetSelecting {
    let filter: SCContentFilter
    init(_ filter: SCContentFilter) { self.filter = filter }
    func select(_ request: CaptureRequest) async throws -> ResolvedTarget {
        guard request.video.systemAudio, !request.video.microphone else { throw CaptureIssue.targetLost }
        var target = try ResolvedTarget(filter: filter)
        target.excludesOwnAudio = false
        return target
    }
    func cancel() {}
    func cleanUp() {}
}

@MainActor
private final class NoMicrophone: PermissionChecking {
    func authorize(_ request: CaptureRequest) async throws {
        guard !request.video.microphone else { throw CaptureIssue.microphonePermission }
    }
}

@MainActor
enum AudioSync {
    static func record(_ arguments: [String]) async throws {
        guard arguments.count >= 3, let seconds = Int(arguments[2]), seconds > 0,
              let rate = Int(arguments[1]).flatMap(FrameRate.init(rawValue:)) else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        let pauseAt = arguments.count > 3 ? Double(arguments[3]) ?? 0 : 0
        let pauseFor = arguments.count > 4 ? Double(arguments[4]) ?? 0 : 0
        let folder = URL(fileURLWithPath: arguments[0], isDirectory: true)
        let store = MediaStore()
        try await store.validate(folder, recording: true)
        guard let screen = NSScreen.main, let displayID = screen.displayID else { throw CaptureIssue.targetLost }

        let origin = (CACurrentMediaTime() + 1).rounded(.up)
        let tone = TestTone(origin: origin)
        let pattern = Pattern(size: screen.frame.size)
        pattern.marker = { TestTone.isLow($0 - origin) }
        let window = NSWindow(contentRect: screen.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) - 1)
        window.collectionBehavior = [.stationary, .ignoresCycle, .canJoinAllSpaces]
        window.contentView = pattern
        window.setFrame(screen.frame, display: true)
        window.orderBack(nil)
        pattern.start()
        defer { pattern.stop(); tone.engine.stop(); window.orderOut(nil); window.close() }
        // A negative pause-at records with System Audio on while this process stays silent throughout.
        if pauseAt >= 0 { try tone.engine.start() }
        try await Task.sleep(for: .milliseconds(500))

        let content = try await SCShareableContent.currentProcess
        let pid = ProcessInfo.processInfo.processIdentifier
        guard let display = content.displays.first(where: { $0.displayID == displayID }),
              let own = content.applications.first(where: { $0.processID == pid }) else {
            throw CaptureIssue.targetLost
        }
        let filter = SCContentFilter(display: display, including: [own], exceptingWindows: [])
        print("CONFIG fps=\(rate.rawValue) seconds=\(seconds) screen=\(Int(screen.frame.width))x\(Int(screen.frame.height)) "
              + "scale=\(screen.backingScaleFactor) refresh=\(screen.maximumFramesPerSecond) output_rate=\(tone.engine.outputNode.outputFormat(forBus: 0).sampleRate) "
              + "pause_at=\(pauseAt) pause_for=\(pauseFor) apps_in_filter=\([own.processID]) pid=\(pid)")

        var session: DirectRecorder?
        let capture = CaptureCoordinator(permissions: NoMicrophone(), selector: OwnProcessTarget(filter), store: store,
                                         makeSession: { let made = DirectRecorder(); session = made; return made })
        // END_AT=<s>: stop the stream behind the recorder's back, as macOS does when it purges
        // startup-disk space. The recorder never sees a Stop request. Reflection only; no app hook.
        let endAt = ProcessInfo.processInfo.environment["END_AT"].flatMap(Double.init)
        let options = RecordingOptions(preset: .fullHD, frameRate: rate, systemAudio: true, microphone: false,
                                       cursor: false, showClicks: false)
        let request = CaptureRequest(mode: .recording, target: .display, folder: folder, video: options)
        var driver: Task<Void, Never>?
        var stopAt: ContinuousClock.Instant?
        let before = ProcessSample.cpuSeconds()
        capture.changed = { [weak capture] in
            guard let capture, capture.phase == .recording, driver == nil else { return }
            driver = Task { @MainActor in
                let began = ContinuousClock.now
                var nextSample = 60.0
                var paused = false, resumed = pauseFor <= 0
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
                    let wall = (ContinuousClock.now - began) / .seconds(1)
                    if !paused, pauseAt >= 0, pauseFor > 0, wall >= pauseAt {
                        paused = true
                        tone.engine.pause()
                        print(String(format: "PAUSE wall=%.2f host=%.4f", wall, CACurrentMediaTime() - origin))
                    }
                    if paused, !resumed, wall >= pauseAt + pauseFor {
                        resumed = true
                        try? tone.engine.start()
                        print(String(format: "RESUME wall=%.2f host=%.4f", wall, CACurrentMediaTime() - origin))
                    }
                    if wall >= nextSample {
                        nextSample = (floor(wall / 60) + 1) * 60
                        let memory = ProcessSample.memory()
                        print(String(format: "SAMPLE wall=%.1f media=%.2f bytes=%lld footprint_mb=%.1f cpu_s=%.2f",
                                     wall, capture.progress.elapsed, capture.progress.bytes, memory.footprint,
                                     ProcessSample.cpuSeconds() - before))
                    }
                    if let endAt, wall >= endAt, let recorder = session,
                       let stream = Mirror(reflecting: recorder).children.first(where: { $0.label == "stream" })?.value as? SCStream {
                        session = nil
                        print(String(format: "EXTERNAL_END wall=%.2f", wall))
                        do {
                            try await stream.stopCapture()
                            print("EXTERNAL_END stopped error=none")
                        } catch {
                            print("EXTERNAL_END stopped error=\(error)")
                        }
                    }
                    if wall >= Double(seconds) {
                        stopAt = .now
                        capture.stop()
                        return
                    }
                }
            }
        }
        let saved: CapturedMedia = try await withCheckedThrowingContinuation { waiting in
            capture.completed = { result, _, warning in
                if let warning { print("INTERRUPTION \(warning)") }
                waiting.resume(with: result ?? .failure(CancellationError()))
            }
            guard capture.start(request) else {
                waiting.resume(throwing: CaptureIssue.recording("Capture did not start"))
                return
            }
        }
        driver?.cancel()
        let finalize = stopAt.map { (ContinuousClock.now - $0) / .milliseconds(1) } ?? -1
        guard let movie = saved.movie else { throw CaptureIssue.invalidMovie }
        print(String(format: "RESULT file=%@ pixels=%@ duration=%.3f audio_tracks=%d bytes=%lld finalize_and_verify_ms=%.0f cpu_s=%.2f window_width=%d",
                     saved.url.path, saved.pixels.description, movie.duration, movie.audioTracks, saved.byteCount,
                     finalize, ProcessSample.cpuSeconds() - before, Int(screen.frame.width)))
    }

    private struct Edge { let time: Double; let toLow: Bool }

    static func analyze(_ arguments: [String]) async throws {
        guard let path = arguments.first else { throw CocoaError(.fileReadInvalidFileName) }
        let asset = AVURLAsset(url: URL(fileURLWithPath: path))
        guard let videoTrack = try await asset.loadTracks(withMediaType: .video).first else { throw CaptureIssue.invalidMovie }
        let audioTracks = try await asset.loadTracks(withMediaType: .audio)
        guard let audioTrack = audioTracks.first else { throw CaptureIssue.missingAudio }
        let videoRange = try await videoTrack.load(.timeRange)
        let audioRange = try await audioTrack.load(.timeRange)
        let assetDuration = try await asset.load(.duration).seconds
        guard let description = try await audioTrack.load(.formatDescriptions).first,
              let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(description)?.pointee else {
            throw CaptureIssue.invalidMovie
        }
        let sampleRate = asbd.mSampleRate
        let codec = String(format: "%c%c%c%c", (asbd.mFormatID >> 24) & 255, (asbd.mFormatID >> 16) & 255,
                           (asbd.mFormatID >> 8) & 255, asbd.mFormatID & 255)
        print(String(format: "TRACKS audio_tracks=%d codec=%@ rate=%.0f channels=%d asset_s=%.4f video_start=%.4f video_s=%.4f audio_start=%.4f audio_s=%.4f audio_minus_video_s=%.4f",
                     audioTracks.count, codec, sampleRate, asbd.mChannelsPerFrame, assetDuration,
                     videoRange.start.seconds, videoRange.duration.seconds, audioRange.start.seconds,
                     audioRange.duration.seconds, audioRange.duration.seconds - videoRange.duration.seconds))

        let videoEdges = try readVideoEdges(asset: asset, track: videoTrack)
        let audio = try readAudio(asset: asset, track: audioTrack, rate: sampleRate)

        // Pair each audio edge with the nearest video edge in the same direction.
        var deltas: [(Double, Double)] = []
        for edge in audio.edges {
            guard let match = videoEdges.filter({ $0.toLow == edge.toLow })
                .min(by: { abs($0.time - edge.time) < abs($1.time - edge.time) }),
                  abs(match.time - edge.time) < TestTone.period / 2 else { continue }
            deltas.append((match.time, edge.time - match.time))
        }
        let values = deltas.map(\.1)
        let mean = values.isEmpty ? 0 : values.reduce(0, +) / Double(values.count)
        let n = Double(deltas.count)
        let mx = deltas.map(\.0).reduce(0, +) / max(n, 1)
        let slope = deltas.count > 2
            ? deltas.reduce(0) { $0 + ($1.0 - mx) * ($1.1 - mean) } / deltas.reduce(0) { $0 + pow($1.0 - mx, 2) }
            : 0
        let tenth = max(1, deltas.count / 10)
        let early = values.prefix(tenth).reduce(0, +) / Double(min(tenth, values.count).clamped(1))
        let late = values.suffix(tenth).reduce(0, +) / Double(min(tenth, values.count).clamped(1))
        print(String(format: "SYNC video_edges=%d audio_edges=%d paired=%d offset_ms_mean=%.1f min=%.1f max=%.1f first10pct=%.1f last10pct=%.1f drift_ms_per_min=%.3f",
                     videoEdges.count, audio.edges.count, deltas.count, mean * 1000, (values.min() ?? 0) * 1000,
                     (values.max() ?? 0) * 1000, early * 1000, late * 1000, slope * 60_000))
        print(String(format: "PITCH low_hz=%.3f high_hz=%.3f low_ratio_ppm=%.0f high_ratio_ppm=%.0f segments=%d",
                     audio.lowHz, audio.highHz, (audio.lowHz / TestTone.low - 1) * 1e6,
                     (audio.highHz / TestTone.high - 1) * 1e6, audio.pitchSegments))
        print(String(format: "AUDIO samples=%lld sample_span_s=%.4f first_pts=%.4f timestamp_gaps=%d gap_total_ms=%.2f overlaps=%d silent_runs=%d longest_silence_s=%.3f silence_total_s=%.3f tone_rms=%.5f loud_windows=%d",
                     audio.samples, Double(audio.samples) / sampleRate, audio.firstPTS, audio.gaps, audio.gapTotal * 1000,
                     audio.overlaps, audio.silentRuns.count, audio.silentRuns.map(\.1).max() ?? 0,
                     audio.silentRuns.map(\.1).reduce(0, +), audio.medianRMS, audio.loudWindows))
        for run in audio.silentRuns.prefix(12) { print(String(format: "SILENCE at=%.3f for=%.3f", run.0, run.1)) }
        // Offsets around each silence: does audio after a pause land at the right media time?
        for run in audio.silentRuns.prefix(4) where run.1 > 0.5 {
            let before = deltas.filter { $0.0 < run.0 }.suffix(5).map(\.1)
            let after = deltas.filter { $0.0 > run.0 + run.1 }.prefix(5).map(\.1)
            func avg(_ v: [Double]) -> Double { v.isEmpty ? .nan : v.reduce(0, +) / Double(v.count) * 1000 }
            print(String(format: "AROUND_SILENCE at=%.3f offset_before_ms=%.1f offset_after_ms=%.1f", run.0, avg(before), avg(after)))
        }
        for chunk in stride(from: 0, to: deltas.count, by: max(1, deltas.count / 8)) {
            print(String(format: "OFFSET t=%.1f ms=%.1f", deltas[chunk].0, deltas[chunk].1 * 1000))
        }
    }

    private static func readVideoEdges(asset: AVURLAsset, track: AVAssetTrack) throws -> [Edge] {
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ])
        output.alwaysCopiesSampleData = false
        reader.add(output)
        guard reader.startReading() else { throw reader.error ?? CaptureIssue.invalidMovie }
        let windowWidth = Double(ProcessInfo.processInfo.environment["PATTERN_WINDOW_WIDTH"] ?? "") ?? 1920
        var edges: [Edge] = []
        var state: Bool?
        var unreadable = 0, frames = 0
        while let sample = output.copyNextSampleBuffer() {
            guard let buffer = CMSampleBufferGetImageBuffer(sample) else { continue }
            frames += 1
            let time = CMSampleBufferGetPresentationTimeStamp(sample).seconds
            CVPixelBufferLockBaseAddress(buffer, .readOnly)
            defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
            guard let base = CVPixelBufferGetBaseAddress(buffer) else { continue }
            let row = CVPixelBufferGetBytesPerRow(buffer)
            let width = CVPixelBufferGetWidth(buffer), height = CVPixelBufferGetHeight(buffer)
            let scale = Double(width) / windowWidth
            func luma(_ cell: Int) -> Double? {
                let point = FrameCode.center(of: cell)
                let x = Int(Double(point.x) * scale), y = Int(Double(point.y) * scale)
                guard x >= 0, y >= 0, x < width, y < height else { return nil }
                let pixel = base.advanced(by: y * row + x * 4).assumingMemoryBound(to: UInt8.self)
                return (Double(pixel[0]) + Double(pixel[1]) + Double(pixel[2])) / 3
            }
            guard let white = luma(0), let black = luma(1), white - black > 80,
                  let value = luma(FrameCode.bits + 2) else { unreadable += 1; continue }
            let low = value > (white + black) / 2
            if let state, state != low { edges.append(Edge(time: time, toLow: low)) }
            state = low
        }
        print("VIDEO frames=\(frames) unreadable=\(unreadable) edges=\(edges.count)")
        return edges
    }

    private struct AudioScan {
        var edges: [Edge] = []
        var samples: Int64 = 0
        var firstPTS = Double.nan
        var gaps = 0, overlaps = 0
        var gapTotal = 0.0
        var silentRuns: [(Double, Double)] = []
        var lowHz = 0.0, highHz = 0.0, pitchSegments = 0
        var medianRMS: Float = 0
        var loudWindows = 0
    }

    private static func readAudio(asset: AVURLAsset, track: AVAssetTrack, rate: Double) throws -> AudioScan {
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            AVFormatIDKey: kAudioFormatLinearPCM, AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsNonInterleaved: false, AVLinearPCMIsBigEndianKey: false, AVNumberOfChannelsKey: 1
        ])
        reader.add(output)
        guard reader.startReading() else { throw reader.error ?? CaptureIssue.invalidMovie }
        var scan = AudioScan()
        let window = Int(rate * 0.005)
        var pending: [Float] = []
        var pendingStart = 0.0
        var expected: Double?
        var rmsValues: [Float] = []
        var state: Bool?          // true while the 1 kHz tone is detected
        var silentSince: Double?
        // Zero crossings for pitch, within one stable tone stretch.
        var crossingFirst: Double?, crossingLast = 0.0, crossings = 0, previousSample: Float = 0, armed = false
        var stretchStart = 0.0
        var lowSum = 0.0, lowCount = 0, highSum = 0.0, highCount = 0

        func goertzel(_ data: ArraySlice<Float>, _ frequency: Double) -> Double {
            let w = 2 * cos(2 * Double.pi * frequency / rate)
            var s1 = 0.0, s2 = 0.0
            for x in data { let s0 = Double(x) + w * s1 - s2; s2 = s1; s1 = s0 }
            return s1 * s1 + s2 * s2 - w * s1 * s2
        }
        func closeStretch(_ end: Double) {
            guard let state, let first = crossingFirst, crossings > 100, end - stretchStart > 1.5 else { return }
            let hz = Double(crossings - 1) / (crossingLast - first)
            if state { lowSum += hz; lowCount += 1 } else { highSum += hz; highCount += 1 }
        }
        func process(_ block: ArraySlice<Float>, at time: Double) {
            var energy: Float = 0
            for x in block { energy += x * x }
            let rms = (energy / Float(block.count)).squareRoot()
            rmsValues.append(rms)
            if rms < TestTone.amplitude * 0.1 {
                if silentSince == nil { silentSince = time }
                return
            }
            if let since = silentSince {
                if time - since >= 0.02 { scan.silentRuns.append((since, time - since)) }
                silentSince = nil
            }
            let low = goertzel(block, TestTone.low) > goertzel(block, TestTone.high)
            if let state, state != low {
                closeStretch(time)
                scan.edges.append(Edge(time: time, toLow: low))
                crossingFirst = nil; crossings = 0; stretchStart = time
            }
            if state == nil { stretchStart = time }
            state = low
            // Count rising zero crossings with linear interpolation, skipping the first and last 0.2 s.
            // A crossing counts only after a clear negative half cycle, so codec noise near zero is ignored.
            for (offset, x) in block.enumerated() {
                defer { previousSample = x }
                if x < -rms * 0.7 { armed = true }
                guard armed, previousSample < 0, x >= 0 else { continue }
                armed = false
                let t = time + (Double(offset) - 1 + Double(-previousSample / (x - previousSample))) / rate
                guard t - stretchStart > 0.2, t - stretchStart < TestTone.period - 0.2 else { continue }
                if crossingFirst == nil { crossingFirst = t }
                crossingLast = t
                crossings += 1
            }
        }

        while let sample = output.copyNextSampleBuffer() {
            let pts = CMSampleBufferGetPresentationTimeStamp(sample).seconds
            let count = CMSampleBufferGetNumSamples(sample)
            if scan.firstPTS.isNaN { scan.firstPTS = pts; pendingStart = pts }
            if let expected {
                let jump = pts - expected
                if jump > 1.5 / rate { scan.gaps += 1; scan.gapTotal += jump }
                else if jump < -1.5 / rate { scan.overlaps += 1 }
                if abs(jump) > 1.5 / rate {
                    // Keep times exact: flush and restart the window grid at the new timestamp.
                    pending.removeAll(keepingCapacity: true)
                    pendingStart = pts
                }
            }
            expected = pts + Double(count) / rate
            scan.samples += Int64(count)
            guard let block = CMSampleBufferGetDataBuffer(sample) else { continue }
            var length = 0
            var pointer: UnsafeMutablePointer<CChar>?
            guard CMBlockBufferGetDataPointer(block, atOffset: 0, lengthAtOffsetOut: nil, totalLengthOut: &length,
                                              dataPointerOut: &pointer) == noErr, let pointer else { continue }
            let floats = UnsafeBufferPointer(start: UnsafeRawPointer(pointer).assumingMemoryBound(to: Float.self),
                                             count: length / 4)
            pending.append(contentsOf: floats)
            var consumed = 0
            while pending.count - consumed >= window {
                process(pending[consumed..<consumed + window], at: pendingStart + Double(consumed) / rate)
                consumed += window
            }
            pending.removeFirst(consumed)
            pendingStart += Double(consumed) / rate
        }
        guard reader.status == .completed else { throw reader.error ?? CaptureIssue.invalidMovie }
        if let since = silentSince { scan.silentRuns.append((since, pendingStart - since)) }
        rmsValues.sort()
        scan.medianRMS = rmsValues.isEmpty ? 0 : rmsValues[rmsValues.count / 2]
        // Anything well above the steady test tone did not come from it.
        scan.loudWindows = rmsValues.filter { $0 > scan.medianRMS * 2 }.count
        scan.lowHz = lowCount > 0 ? lowSum / Double(lowCount) : 0
        scan.highHz = highCount > 0 ? highSum / Double(highCount) : 0
        scan.pitchSegments = lowCount + highCount
        return scan
    }
}

private extension Int {
    func clamped(_ low: Int) -> Int { Swift.max(low, self) }
}
