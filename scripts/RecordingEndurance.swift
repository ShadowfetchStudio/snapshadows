// Recording endurance and frame-consistency harness. Not part of the app build.
//
// It records only a window that this process owns, through the app's own CaptureCoordinator,
// DirectRecorder (ScreenCaptureKit and AVAssetWriter, silent H.264 MOV) and MediaStore. The window
// sits below the desktop picture, so nothing appears on screen, and ScreenCaptureKit captures
// it through SCShareableContent.currentProcess, which needs no screen-recording permission.
// No desktop, other windows, system audio, microphone or clipboard are touched.
//
// Every display refresh writes a 24-bit frame number into the pattern and scrolls a detailed
// texture across the whole frame, so the encoder sees continuous motion. `analyze` decodes the
// movie and reads the number back to count delivered, repeated and skipped frames.
//
//   RecordingEndurance record <folder> <1080|720|480|native> <30|60> <seconds> [window-width-points]
//     STILL_AT=<s> STILL_FOR=<s> hold the pattern still for a stretch of the recording.
//     HIDE_AT=<s> HIDE_FOR=<s> [HIDE_MODE=app] take the window off screen for a stretch, then show it again.
//   RecordingEndurance analyze <movie>
//   RecordingEndurance scan <folder>
//   RecordingEndurance churn <folder> <cycles>   (start and stop at every stage of startup)
//   RecordingEndurance shots <folder> <count> [window-width-points]   (screenshot latency, PNG, own window)
//   RecordingEndurance audio <folder> <30|60> <seconds> [pause-at pause-for]   (see AudioSync.swift)
//   RecordingEndurance analyze-audio <movie>
import AppKit
import AVFoundation
import Darwin
import QuartzCore
@preconcurrency import ScreenCaptureKit

enum FrameCode {
    static let bits = 24
    static let cell: CGFloat = 24
    static let pitch: CGFloat = 32
    static let top: CGFloat = 16
    static let left: CGFloat = 16

    /// Cell 0 is always white and cell 1 always black; the data bits follow. Points from the top left.
    static func center(of cell: Int) -> CGPoint {
        CGPoint(x: left + CGFloat(cell) * pitch + Self.cell / 2, y: top + Self.cell / 2)
    }
}

/// A layer-hosting view: compositing does the work, so even a 4K pattern costs little CPU.
@MainActor
final class Pattern: NSView {
    private let texture = CALayer()
    private var cells: [CALayer] = []
    private(set) var frame_ = 0
    private var link: CADisplayLink?
    /// White or black for the cell after the frame number, from the host time the frame is shown.
    var marker: ((CFTimeInterval) -> Bool)?

    init(size: CGSize) {
        super.init(frame: CGRect(origin: .zero, size: size))
        let root = CALayer()
        root.backgroundColor = NSColor.black.cgColor
        layer = root
        wantsLayer = true
        texture.contents = Self.makeTexture(CGSize(width: size.width + 512, height: size.height + 512))
        texture.frame = CGRect(x: -256, y: -256, width: size.width + 512, height: size.height + 512)
        texture.actions = ["position": NSNull()]
        root.addSublayer(texture)
        let strip = CALayer()
        strip.backgroundColor = NSColor(white: 0.5, alpha: 1).cgColor
        // Layer coordinates start at the bottom left. The code strip sits at the top of the frame.
        let stripHeight = FrameCode.top * 2 + FrameCode.cell
        strip.frame = CGRect(x: 0, y: size.height - stripHeight,
                             width: FrameCode.left * 2 + CGFloat(FrameCode.bits + 3) * FrameCode.pitch, height: stripHeight)
        root.addSublayer(strip)
        for index in 0..<(FrameCode.bits + 3) {
            let cell = CALayer()
            let center = FrameCode.center(of: index)
            cell.frame = CGRect(x: center.x - FrameCode.cell / 2, y: size.height - center.y - FrameCode.cell / 2,
                                width: FrameCode.cell, height: FrameCode.cell)
            cell.backgroundColor = index == 1 ? NSColor.black.cgColor : NSColor.white.cgColor
            cell.actions = ["backgroundColor": NSNull()]
            root.addSublayer(cell)
            cells.append(cell)
        }
    }

    required init?(coder: NSCoder) { nil }

    func start() {
        let link = displayLink(target: self, selector: #selector(step(_:)))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    func stop() { link?.invalidate() }
    /// Holds the pattern completely still, so the window has no changes to deliver.
    func hold(_ still: Bool) { link?.isPaused = still }

    @objc private func step(_ link: CADisplayLink) {
        frame_ += 1
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for bit in 0..<FrameCode.bits {
            let on = (frame_ >> bit) & 1 == 1
            cells[bit + 2].backgroundColor = on ? NSColor.white.cgColor : NSColor.black.cgColor
        }
        if let marker {
            cells[FrameCode.bits + 2].backgroundColor = marker(link.targetTimestamp) ? NSColor.white.cgColor : NSColor.black.cgColor
        }
        // Scroll diagonally through the texture so every macroblock changes every frame.
        let dx = CGFloat((frame_ * 7) % 512), dy = CGFloat((frame_ * 3) % 512)
        texture.position = CGPoint(x: bounds.width / 2 + 256 - dx, y: bounds.height / 2 + 256 - dy)
        CATransaction.commit()
    }

    /// Text-like rows, panels and photos at random, from a fixed seed, like scrolling a busy page.
    private static func makeTexture(_ size: CGSize) -> CGImage? {
        guard let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        var seed: UInt64 = 0x5EED_CAFE
        func random() -> CGFloat {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat((seed >> 33) & 0xFFFF) / 65535
        }
        context.setFillColor(CGColor(gray: 0.96, alpha: 1))
        context.fill(CGRect(origin: .zero, size: size))
        for _ in 0..<Int(size.width * size.height / 9000) {
            let rect = CGRect(x: random() * size.width, y: random() * size.height,
                              width: 20 + random() * 240, height: random() < 0.7 ? 6 + random() * 6 : 40 + random() * 160)
            context.setFillColor(CGColor(red: random(), green: random(), blue: random(), alpha: 0.35 + random() * 0.65))
            context.fill(rect)
        }
        return context.makeImage()
    }
}

@MainActor
private final class HiddenWindowTarget: TargetSelecting {
    private let source: SCWindow
    init(_ source: SCWindow) { self.source = source }
    func select(_ request: CaptureRequest) async throws -> ResolvedTarget {
        guard request.target == .window, !request.video.expectsAudio,
              source.owningApplication?.processID == ProcessInfo.processInfo.processIdentifier else {
            throw CaptureIssue.targetLost
        }
        return try ResolvedTarget(filter: SCContentFilter(desktopIndependentWindow: source))
    }
    func cancel() {}
    func cleanUp() {}
}

/// Window captures never ask for screen access. Skip even the preflight query.
@MainActor
private final class NoPrompts: PermissionChecking {
    func authorize(_ request: CaptureRequest) async throws {
        guard request.target == .window, !request.video.expectsAudio else { throw CaptureIssue.screenPermission }
    }
}

enum ProcessSample {
    static func memory() -> (resident: Double, footprint: Double) {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return (0, 0) }
        return (Double(info.resident_size) / 1_048_576, Double(info.phys_footprint) / 1_048_576)
    }

    /// Seconds since the last keyboard or mouse event in this login session. Read-only, no permission.
    static func idleSeconds() -> Double {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
    }

    /// Whether the login session's screen is locked. ScreenCaptureKit delivers fewer frames then.
    static func screenLocked() -> Bool {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        return (session?["CGSSessionScreenIsLocked"] as? Bool) ?? false
    }

    static func cpuSeconds() -> Double {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        func seconds(_ t: timeval) -> Double { Double(t.tv_sec) + Double(t.tv_usec) / 1e6 }
        return seconds(usage.ru_utime) + seconds(usage.ru_stime)
    }
}

@main
@MainActor
struct RecordingEndurance {
    static func main() {
        // Line-buffer output so samples reach the log while a long run is still going.
        setvbuf(stdout, nil, _IOLBF, 0)
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        // A background tool is a candidate for App Nap, which would throttle the pattern.
        let activity = ProcessInfo.processInfo.beginActivity(
            options: [.userInitiatedAllowingIdleSystemSleep, .latencyCritical], reason: "Recording endurance run")
        Task { @MainActor in
            do {
                let arguments = Array(CommandLine.arguments.dropFirst())
                switch arguments.first {
                case "record": try await record(Array(arguments.dropFirst()))
                case "analyze": try await analyze(Array(arguments.dropFirst()))
                case "scan": scan(Array(arguments.dropFirst()))
                case "churn": try await churn(Array(arguments.dropFirst()))
                case "shots": try await shots(Array(arguments.dropFirst()))
                case "audio": try await AudioSync.record(Array(arguments.dropFirst()))
                case "analyze-audio": try await AudioSync.analyze(Array(arguments.dropFirst()))
                default: throw CocoaError(.featureUnsupported)
                }
                ProcessInfo.processInfo.endActivity(activity)
                exit(EXIT_SUCCESS)
            } catch {
                print("FAILED \(error.localizedDescription) (\(error))")
                exit(EXIT_FAILURE)
            }
        }
        app.run()
    }

    static func record(_ arguments: [String]) async throws {
        guard arguments.count >= 4, let seconds = Int(arguments[3]), seconds > 0,
              let rate = Int(arguments[2]).flatMap(FrameRate.init(rawValue:)) else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        let preset: VideoPreset = arguments[1] == "native" ? .native : VideoPreset(rawValue: Int(arguments[1]) ?? 0) ?? .fullHD
        let width = CGFloat(arguments.count > 4 ? Int(arguments[4]) ?? 1920 : 1920)
        let size = CGSize(width: width, height: (width * 9 / 16).rounded())
        let folder = URL(fileURLWithPath: arguments[0], isDirectory: true)
        let store = MediaStore()
        try await store.validate(folder, recording: true)

        let (window, pattern, source) = try await hiddenWindow(size: size)
        defer { pattern.stop(); window.orderOut(nil); window.close() }
        let screen = window.screen
        print("CONFIG preset=\(preset.label) fps=\(rate.rawValue) seconds=\(seconds) window=\(Int(size.width))x\(Int(size.height)) "
              + "display=\(screen?.localizedName ?? "none") refresh=\(screen?.maximumFramesPerSecond ?? 0) "
              + "scale=\(screen?.backingScaleFactor ?? 0) pid=\(getpid())")
        let capture = CaptureCoordinator(permissions: NoPrompts(), selector: HiddenWindowTarget(source), store: store)
        let options = RecordingOptions(preset: preset, frameRate: rate, systemAudio: false, microphone: false,
                                       cursor: false, showClicks: false)
        let request = CaptureRequest(mode: .recording, target: .window, folder: folder, video: options)

        let start = ContinuousClock.now
        var recordingAt: ContinuousClock.Instant?
        var stopAt: ContinuousClock.Instant?
        var sampler: Task<Void, Never>?
        var phases: [CapturePhase] = []
        capture.changed = { [weak capture] in
            guard let capture, phases.last != capture.phase else { return }
            phases.append(capture.phase)
            guard capture.phase == .recording, recordingAt == nil else { return }
            recordingAt = .now
            // STILL_AT and STILL_FOR (seconds into the recording): hold the window still, then move again.
            let environment = ProcessInfo.processInfo.environment
            if let at = environment["STILL_AT"].flatMap(Double.init), let length = environment["STILL_FOR"].flatMap(Double.init) {
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(at))
                    pattern.hold(true)
                    print(String(format: "STILL from=%.1f for=%.1f", at, length))
                    try? await Task.sleep(for: .seconds(length))
                    pattern.hold(false)
                    print("MOVING again")
                }
            }
            // HIDE_AT and HIDE_FOR: take the window off screen, as hiding the app does, then show it again.
            if let at = environment["HIDE_AT"].flatMap(Double.init), let length = environment["HIDE_FOR"].flatMap(Double.init) {
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(at))
                    // HIDE_MODE=app hides this process, as Command-H does. Otherwise the window is ordered out.
                    let wholeApp = environment["HIDE_MODE"] == "app"
                    if wholeApp { NSApp.hide(nil) } else { window.orderOut(nil) }
                    let listed = (CGWindowListCopyWindowInfo([.optionIncludingWindow], CGWindowID(window.windowNumber)) as? [[String: Any]])?.count ?? -1
                    print(String(format: "HIDDEN from=%.1f for=%.1f mode=%@ still_listed=%d", at, length, wholeApp ? "app" : "window", listed))
                    try? await Task.sleep(for: .seconds(length))
                    if wholeApp { NSApp.unhideWithoutActivation() } else { window.orderBack(nil) }
                    print("SHOWN again")
                }
            }
            let ticks0 = pattern.frame_
            sampler = Task { @MainActor in
                var last = ContinuousClock.now
                var lastTicks = ticks0
                let began = ContinuousClock.now
                while !Task.isCancelled {
                    // Don't round short or non-multiple runs up to the next sample interval.
                    let wake = min(last.advanced(by: .seconds(10)), began.advanced(by: .seconds(seconds)))
                    do { try await Task.sleep(until: wake, clock: .continuous) } catch { return }
                    let now = ContinuousClock.now
                    let wall = (now - began) / .seconds(1)
                    let memory = ProcessSample.memory()
                    let ticks = pattern.frame_
                    let tickRate = Double(ticks - lastTicks) / ((now - last) / .seconds(1))
                    last = now
                    lastTicks = ticks
                    print(String(format: "SAMPLE wall=%.1f media=%.2f bytes=%lld rss_mb=%.1f footprint_mb=%.1f cpu_s=%.2f pattern_hz=%.1f phase=%@ idle_s=%.0f locked=%d",
                                 wall, capture.progress.elapsed, capture.progress.bytes, memory.resident,
                                 memory.footprint, ProcessSample.cpuSeconds(), tickRate, capture.phase.label,
                                 ProcessSample.idleSeconds(), ProcessSample.screenLocked() ? 1 : 0))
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
        sampler?.cancel()
        let done = ContinuousClock.now
        guard let movie = saved.movie else { throw CaptureIssue.invalidMovie }
        let startup = recordingAt.map { ($0 - start) / .milliseconds(1) } ?? -1
        let finalize = stopAt.map { (done - $0) / .milliseconds(1) } ?? -1
        let memory = ProcessSample.memory()
        print(String(format: "RESULT file=%@ pixels=%@ duration=%.3f nominal_fps=%.2f bytes=%lld startup_ms=%.0f finalize_and_verify_ms=%.0f rss_mb=%.1f footprint_mb=%.1f cpu_s=%.2f phases=%@",
                     saved.url.path, saved.pixels.description, movie.duration, movie.nominalFPS, saved.byteCount,
                     startup, finalize, memory.resident, memory.footprint, ProcessSample.cpuSeconds(),
                     phases.map(\.label).joined(separator: ">")))
        guard stopAt != nil, movie.duration >= Double(seconds) - 0.5 else {
            throw CaptureIssue.recording("Recording ended before the requested duration. Inspect the saved movie.")
        }
    }

    /// A window of this process below the desktop picture, showing the numbered pattern.
    fileprivate static func hiddenWindow(size: CGSize) async throws -> (NSWindow, Pattern, SCWindow) {
        let pattern = Pattern(size: size)
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: .borderless,
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.hasShadow = false
        window.ignoresMouseEvents = true
        // Below the desktop picture: on a display, so it is composited and captured, yet never visible.
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) - 1)
        window.collectionBehavior = [.stationary, .ignoresCycle, .canJoinAllSpaces]
        window.contentView = pattern
        window.setFrame(CGRect(origin: .zero, size: size), display: true)
        window.orderBack(nil)
        pattern.start()
        try await Task.sleep(for: .milliseconds(500))
        let content = try await SCShareableContent.currentProcess
        guard let source = content.windows.first(where: { Int($0.windowID) == window.windowNumber }) else {
            pattern.stop()
            window.close()
            throw CaptureIssue.targetLost
        }
        return (window, pattern, source)
    }

    /// Starts and stops real recordings at every stage of startup, back to back, through one
    /// coordinator as the app uses it. Each stop must end in a published movie or an error
    /// that names the kept file; nothing may be left behind silently.
    static func churn(_ arguments: [String]) async throws {
        guard arguments.count >= 2, let cycles = Int(arguments[1]), cycles > 0 else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        let folder = URL(fileURLWithPath: arguments[0], isDirectory: true)
        let size = CGSize(width: 1280, height: 720)
        let (window, pattern, source) = try await hiddenWindow(size: size)
        defer { pattern.stop(); window.orderOut(nil); window.close() }
        let capture = CaptureCoordinator(permissions: NoPrompts(), selector: HiddenWindowTarget(source), store: MediaStore())
        let options = RecordingOptions(preset: .hd, frameRate: .sixty, systemAudio: false, microphone: false,
                                       cursor: false, showClicks: false)
        let request = CaptureRequest(mode: .recording, target: .window, folder: folder, video: options)
        // Where to stop: as soon as the stream is starting, 100 ms into startup, the moment the
        // first frame is written, and 0.3 s and 2 s into the recording.
        let plans: [(String, CapturePhase, Int)] = [("starting+0", .starting, 0), ("starting+100ms", .starting, 100),
                                                    ("recording+0", .recording, 0), ("recording+300ms", .recording, 300),
                                                    ("recording+2s", .recording, 2000)]
        let memoryBefore = ProcessSample.memory()
        var saved = 0, failed = 0, slowest = 0.0
        var failures: [String: Int] = [:]
        for cycle in 0..<cycles {
            let (label, phase, delay) = plans[cycle % plans.count]
            var stopAt: ContinuousClock.Instant?
            var armed = false
            capture.changed = { [weak capture] in
                guard let capture, !armed, capture.phase == phase else { return }
                armed = true
                Task { @MainActor in
                    if delay > 0 { try? await Task.sleep(for: .milliseconds(delay)) }
                    stopAt = .now
                    capture.stop()
                }
            }
            let began = ContinuousClock.now
            let outcome: (CapturedMedia?, Error?, String?) = await withCheckedContinuation { waiting in
                capture.completed = { result, _, warning in
                    switch result {
                    case .success(let media): waiting.resume(returning: (media, nil, warning))
                    case .failure(let error): waiting.resume(returning: (nil, error, warning))
                    case nil: waiting.resume(returning: (nil, CancellationError(), warning))
                    }
                }
                guard capture.start(request) else {
                    waiting.resume(returning: (nil, CaptureIssue.recording("did not start"), nil))
                    return
                }
            }
            let end = ContinuousClock.now
            let stopToDone = stopAt.map { (end - $0) / .milliseconds(1) } ?? -1
            slowest = max(slowest, stopToDone)
            let total = (end - began) / .milliseconds(1)
            if let media = outcome.0 {
                saved += 1
                print(String(format: "CYCLE %d %@ saved duration=%.2f bytes=%lld stop_to_done_ms=%.0f total_ms=%.0f warning=%@",
                             cycle, label, media.movie?.duration ?? -1, media.byteCount, stopToDone, total, outcome.2 ?? "-"))
            } else {
                failed += 1
                let text = (outcome.1?.localizedDescription ?? "-").replacingOccurrences(of: "\n", with: " ")
                failures[label + ": " + text, default: 0] += 1
                print(String(format: "CYCLE %d %@ failed stop_to_done_ms=%.0f total_ms=%.0f error=%@ kept=%@",
                             cycle, label, stopToDone, total, text,
                             (outcome.1 as? CaptureIssue)?.recoveryURL?.lastPathComponent ?? "-"))
            }
            guard capture.isIdle else { throw CaptureIssue.recording("coordinator not idle after cycle \(cycle)") }
        }
        let memoryAfter = ProcessSample.memory()
        let (unfinished, _) = MediaStore.history(in: folder, limit: 0)
        let movies = ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [])
            .filter { $0.hasSuffix(".mov") && !StagedFile.isStagedName($0) }
        print(String(format: "CHURN cycles=%d saved=%d failed=%d published=%d partials=%d slowest_stop_ms=%.0f footprint_mb=%.1f->%.1f",
                     cycles, saved, failed, movies.count, unfinished.count, slowest, memoryBefore.footprint, memoryAfter.footprint))
        for (text, count) in failures.sorted(by: { $0.key < $1.key }) { print("FAILURE x\(count) \(text)") }
    }

    /// Screenshot latency of this process's own pattern window: the capture call alone, then the
    /// app's whole path (coordinator, capture, PNG encoding and save) from start to completion.
    static func shots(_ arguments: [String]) async throws {
        guard arguments.count >= 2, let count = Int(arguments[1]), count > 0 else { throw CocoaError(.fileWriteInvalidFileName) }
        let folder = URL(fileURLWithPath: arguments[0], isDirectory: true)
        let width = CGFloat(arguments.count > 2 ? Int(arguments[2]) ?? 1920 : 1920)
        let (window, pattern, source) = try await hiddenWindow(size: CGSize(width: width, height: (width * 9 / 16).rounded()))
        defer { pattern.stop(); window.orderOut(nil); window.close() }
        let target = try ResolvedTarget(filter: SCContentFilter(desktopIndependentWindow: source))
        let engine = ScreenshotEngine()
        var direct: [Double] = []
        for _ in 0..<count {
            let began = ContinuousClock.now
            _ = try await engine.capture(target)
            direct.append((ContinuousClock.now - began) / .milliseconds(1))
        }
        let capture = CaptureCoordinator(permissions: NoPrompts(), selector: HiddenWindowTarget(source), store: MediaStore())
        let request = CaptureRequest(mode: .screenshot, target: .window, folder: folder)
        var whole: [Double] = []
        var bytes: Int64 = 0
        for _ in 0..<count {
            let began = ContinuousClock.now
            let media: CapturedMedia = try await withCheckedThrowingContinuation { waiting in
                capture.completed = { result, _, _ in waiting.resume(with: result ?? .failure(CancellationError())) }
                guard capture.start(request) else {
                    waiting.resume(throwing: CaptureIssue.recording("Capture did not start"))
                    return
                }
            }
            whole.append((ContinuousClock.now - began) / .milliseconds(1))
            bytes = media.byteCount
        }
        func summary(_ values: [Double]) -> String {
            let sorted = values.sorted()
            return String(format: "first=%.1f p50=%.1f p95=%.1f max=%.1f", values[0], sorted[sorted.count / 2],
                          sorted[min(sorted.count - 1, Int(Double(sorted.count - 1) * 0.95))], sorted.last!)
        }
        print("SHOTS count=\(count) pixels=\(target.pixels) capture_ms \(summary(direct)) | saved_png_ms \(summary(whole)) bytes=\(bytes) footprint_mb=\(String(format: "%.1f", ProcessSample.memory().footprint))")
    }

    /// Decodes every frame and reads the frame number back.
    static func analyze(_ arguments: [String]) async throws {
        guard let path = arguments.first else { throw CocoaError(.fileReadInvalidFileName) }
        let url = URL(fileURLWithPath: path)
        let began = ContinuousClock.now
        let inspected = try await inspect(url)
        let inspectMs = (ContinuousClock.now - began) / .milliseconds(1)
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw CaptureIssue.invalidMovie }
        let nominal = try await track.load(.nominalFrameRate)
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ])
        output.alwaysCopiesSampleData = false
        reader.add(output)
        guard reader.startReading() else { throw reader.error ?? CaptureIssue.invalidMovie }

        var count = 0, unreadable = 0, repeated = 0, skipped = 0, skippedFrames = 0, backwards = 0
        var previousCode: Int?
        var previousTime: Double?
        var firstTime = 0.0, lastTime = 0.0
        var deltas: [Double] = []
        var perMinute: [Int: Int] = [:]
        var maxSkip = 0
        var steps: [Int: Int] = [:]
        var gaps: [String] = []
        while let sample = output.copyNextSampleBuffer() {
            guard let buffer = CMSampleBufferGetImageBuffer(sample) else { continue }
            let time = CMSampleBufferGetPresentationTimeStamp(sample).seconds
            if count == 0 { firstTime = time }
            if let previousTime {
                let delta = time - previousTime
                if delta <= 0 { backwards += 1 }
                if delta > 0.05, gaps.count < 20 { gaps.append(String(format: "%.2fs+%.0fms", time - firstTime, delta * 1000)) }
                deltas.append(delta)
            }
            previousTime = time
            lastTime = time
            perMinute[Int((time - firstTime) / 60), default: 0] += 1
            count += 1
            guard let code = read(buffer) else { unreadable += 1; continue }
            if let previousCode {
                let step = code - previousCode
                steps[min(max(step, -1), 9), default: 0] += 1
                if step == 0 { repeated += 1 }
                else if step > 1 { skipped += 1; skippedFrames += step - 1; maxSkip = max(maxSkip, step - 1) }
                else if step < 0 { backwards += 1 }
            }
            previousCode = code
        }
        guard reader.status == .completed else { throw reader.error ?? CaptureIssue.invalidMovie }
        deltas.sort()
        func percentile(_ p: Double) -> Double {
            deltas.isEmpty ? 0 : deltas[min(deltas.count - 1, Int(Double(deltas.count - 1) * p))] * 1000
        }
        let interval = nominal > 0 ? 1 / Double(nominal) : 0
        let late = deltas.filter { interval > 0 && $0 > interval * 1.5 }.count
        let span = lastTime - firstTime
        let minutes = perMinute.keys.sorted().map { "\($0):\(perMinute[$0]!)" }.joined(separator: ",")
        print(String(format: "ANALYSIS frames=%d span_s=%.3f mean_fps=%.2f nominal_fps=%.2f unreadable=%d repeated=%d skip_events=%d skipped_frames=%d max_skip=%d backwards=%d delta_ms_p50=%.2f p95=%.2f p99=%.2f max=%.2f late_gt_1.5x=%d inspect_ms=%.0f app_inspector=%@",
                     count, span, span > 0 ? Double(count - 1) / span : 0, nominal, unreadable, repeated, skipped,
                     skippedFrames, maxSkip, backwards, percentile(0.5), percentile(0.95), percentile(0.99),
                     (deltas.last ?? 0) * 1000, late, inspectMs, inspected))
        print("PER_MINUTE \(minutes)")
        // Interval histogram in milliseconds, and how many pattern refreshes each frame advanced (9 = 9 or more).
        let edges: [Double] = [0, 12, 17.5, 22.5, 27.5, 35, 50, 100, .infinity]
        let buckets = zip(edges, edges.dropFirst()).map { low, high in
            "\(Int(low))-\(high.isFinite ? String(Int(high)) : "inf"):\(deltas.filter { $0 * 1000 > low && $0 * 1000 <= high }.count)"
        }
        print("GAPS_OVER_50MS \(gaps.isEmpty ? "none" : gaps.joined(separator: " "))")
        print("INTERVALS_MS \(buckets.joined(separator: " "))")
        print("PATTERN_STEPS \(steps.keys.sorted().map { "\($0):\(steps[$0]!)" }.joined(separator: " "))")
    }

    /// The app's own verification, as used before a movie is published.
    static func inspect(_ url: URL) async throws -> String {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { return "no-video-track" }
        let size = try await track.load(.naturalSize)
        let pixels = try PixelSize(points: size, scale: 1)
        do {
            let info = try await MovieInspector.inspect(url, expected: pixels, expectsAudio: false)
            return "ok(\(info.pixels),\(String(format: "%.1f", info.duration))s)"
        } catch {
            return "rejected(\(error))"
        }
    }

    private static func read(_ buffer: CVPixelBuffer) -> Int? {
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { return nil }
        let row = CVPixelBufferGetBytesPerRow(buffer)
        let width = CVPixelBufferGetWidth(buffer), height = CVPixelBufferGetHeight(buffer)
        // The movie may be scaled down from the window. The window width is 16:9 like the frame.
        let windowWidth = Double(ProcessInfo.processInfo.environment["PATTERN_WINDOW_WIDTH"] ?? "") ?? 1920
        let scale = Double(width) / windowWidth
        func luma(_ cell: Int) -> Double? {
            let point = FrameCode.center(of: cell)
            let x = Int(Double(point.x) * scale), y = Int(Double(point.y) * scale)
            guard x >= 0, y >= 0, x < width, y < height else { return nil }
            let pixel = base.advanced(by: y * row + x * 4).assumingMemoryBound(to: UInt8.self)
            return (Double(pixel[0]) + Double(pixel[1]) + Double(pixel[2])) / 3
        }
        guard let white = luma(0), let black = luma(1), white - black > 80 else { return nil }
        let threshold = (white + black) / 2
        var code = 0
        for bit in 0..<FrameCode.bits {
            guard let value = luma(bit + 2) else { return nil }
            if value > threshold { code |= 1 << bit }
        }
        return code
    }

    /// What a relaunched app lists for the folder: the same scan the panel uses.
    static func scan(_ arguments: [String]) {
        let folder = URL(fileURLWithPath: arguments.first ?? ".", isDirectory: true)
        let (unfinished, recent) = MediaStore.history(in: folder, limit: 6)
        print("UNFINISHED \(unfinished.count) \(unfinished.map(\.lastPathComponent))")
        print("RECENT \(recent.count) \(recent.map(\.lastPathComponent))")
    }
}
