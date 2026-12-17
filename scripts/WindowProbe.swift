// Integration test executable. It only ever targets its own generated window.
// The normal app build does not include this file.
import AppKit
import QuartzCore
import AVFoundation
@preconcurrency import ScreenCaptureKit

private final class Pattern: NSView {
    private(set) var draws = 0
    private var previousDraw: TimeInterval?
    private(set) var longestDrawGap: TimeInterval = 0
    private(set) var occludedDraws = 0

    func beginMeasurement() {
        previousDraw = ProcessInfo.processInfo.systemUptime
        longestDrawGap = 0
        occludedDraws = 0
    }

    var drawGapIncludingTail: TimeInterval {
        let now = ProcessInfo.processInfo.systemUptime
        return max(longestDrawGap, now - (previousDraw ?? now))
    }

    var tick = 0 { didSet { needsDisplay = true } }
    override var isOpaque: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let now = ProcessInfo.processInfo.systemUptime
        if let previousDraw { longestDrawGap = max(longestDrawGap, now - previousDraw) }
        previousDraw = now
        if window?.occlusionState.contains(.visible) == false { occludedDraws += 1 }
        draws += 1
        let navy = NSColor(srgbRed: 0.035, green: 0.07, blue: 0.16, alpha: 1)
        let indigo = NSColor(srgbRed: 0.17, green: 0.21, blue: 0.48, alpha: 1)
        NSGradient(starting: navy, ending: indigo)?.draw(in: bounds, angle: 30)
        for (x, y, color) in [(0.0, 0.0, NSColor.red), (bounds.maxX - 64, 0.0, NSColor.green),
                              (0.0, bounds.maxY - 64, NSColor.yellow), (bounds.maxX - 64, bounds.maxY - 64, NSColor.blue)] {
            color.setFill()
            NSRect(x: x, y: y, width: 64, height: 64).fill()
        }
        let style: [NSAttributedString.Key: Any] = [.foregroundColor: NSColor.white,
                                                   .font: NSFont.monospacedDigitSystemFont(ofSize: 72, weight: .medium)]
        let text = "SnapShadows  ·  \(String(format: "%04d", tick))" as NSString
        text.draw(at: CGPoint(x: bounds.midX - text.size(withAttributes: style).width / 2, y: bounds.midY),
                  withAttributes: style)
        NSColor.systemOrange.setFill()
        let x = (bounds.width - 160) * CGFloat(tick % 120) / 120
        NSBezierPath(ovalIn: CGRect(x: x, y: bounds.midY - 180, width: 160, height: 160)).fill()
    }
}

/// Provide a fixed, process-owned target instead of presenting a system picker.
/// All capture, progress, finalization and storage code still goes through the app.
@MainActor
private final class ProbeWindow: TargetSelecting {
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

@main
@MainActor
struct WindowProbe {
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        Task { @MainActor in
            do {
                try await run()
                exit(EXIT_SUCCESS)
            } catch {
                print("Probe stopped: \(error.localizedDescription)")
                exit(EXIT_FAILURE)
            }
        }
        app.run()
    }

    static func run() async throws {
        guard CommandLine.arguments.count == 2 else { throw CocoaError(.fileWriteInvalidFileName) }
        let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let store = MediaStore()
        try await store.validate(folder, recording: true)

        let rect = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        let pattern = Pattern(frame: rect)
        let window = NSWindow(contentRect: rect, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.hasShadow = false
        window.ignoresMouseEvents = true
        pattern.wantsLayer = true
        window.contentView = pattern
        window.title = "SnapShadows test pattern"
        window.orderBack(nil)
        window.display()
        defer { window.orderOut(nil); window.close() }
        try await Task.sleep(for: .milliseconds(500))

        let shareable = try await SCShareableContent.currentProcess
        guard let source = shareable.windows.first(where: { Int($0.windowID) == window.windowNumber
            && $0.owningApplication?.processID == ProcessInfo.processInfo.processIdentifier }) else {
            throw CaptureIssue.targetLost
        }
        let resolved = try ResolvedTarget(filter: SCContentFilter(desktopIndependentWindow: source))
        print("Source \(resolved.pixels). H.264 available: \(SCRecordingOutputConfiguration().availableVideoCodecTypes.contains(.h264))")
        print("Containers: \(SCRecordingOutputConfiguration().availableOutputFileTypes.map(\.rawValue))")
        let coordinator = CaptureCoordinator(permissions: Permissions(), selector: ProbeWindow(source), store: store)
        let still = try await exercise(coordinator, mode: .screenshot, preset: .fullHD, rate: .thirty, seconds: 0,
                                       folder: folder)
        print("PNG \(still.pixels), \(still.byteCount) bytes")
        guard still.pixels == resolved.pixels else { throw CaptureIssue.pngEncoding }

        try await checkRegion(window: window, source: source, available: shareable, folder: folder, store: store)

        // The generated window sits behind the user's windows. Keep its animation
        // running even when App Nap would otherwise throttle this background probe.
        let activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep,
                                                             reason: "Generate the capture test pattern")
        defer { ProcessInfo.processInfo.endActivity(activity) }
        // Animate a second marker on the render server so capture sees motion
        // even when AppKit coalesces updates to the background window.
        let marker = CALayer()
        marker.backgroundColor = NSColor.systemPink.cgColor
        marker.frame = CGRect(x: 80, y: 110, width: 100, height: 100)
        pattern.layer?.addSublayer(marker)
        let sweep = CABasicAnimation(keyPath: "position.x")
        sweep.fromValue = 130
        sweep.toValue = rect.width - 130
        sweep.duration = 1
        sweep.autoreverses = true
        sweep.repeatCount = .infinity
        let staticPattern = ProcessInfo.processInfo.environment["PROBE_STATIC"] == "1"
        if !staticPattern { marker.add(sweep, forKey: "probeMotion") }
        let animation = Task { @MainActor in
            while !Task.isCancelled && !staticPattern {
                pattern.tick += 1
                pattern.displayIfNeeded()
                pattern.layer?.displayIfNeeded()
                CATransaction.flush()
                // Target a faster cadence than the highest requested capture rate.
                do { try await Task.sleep(for: .milliseconds(12)) } catch { return }
            }
        }
        defer { animation.cancel() }

        var runs: [(VideoPreset, FrameRate, Int)] = [(.fullHD, .thirty, 5), (.hd, .thirty, 3), (.compact, .thirty, 3),
                                                      (.native, .thirty, 3), (.fullHD, .sixty, 5)]
        if let long = ProcessInfo.processInfo.environment["PROBE_LONG_SECONDS"].flatMap(Int.init), long > 0 {
            runs.append((.fullHD, .thirty, long))
        }
        if staticPattern { runs = [(.hd, .thirty, 8)] }
        var sparse: [String] = []
        for (preset, rate, seconds) in runs {
            pattern.beginMeasurement()
            let tick = pattern.draws
            let saved = try await exercise(coordinator, mode: .recording, preset: preset, rate: rate,
                                           seconds: seconds, folder: folder)
            guard let info = saved.movie else { throw CaptureIssue.invalidMovie }
            print("MOV \(preset.label)@\(rate.rawValue) \(saved.pixels), \(String(format: "%.3f", info.duration)) s, \(info.nominalFPS) nominal FPS, \(info.audioTracks) audio tracks, \(saved.byteCount) bytes")
            let ticks = pattern.draws - tick
            print("Source draw gap \(pattern.drawGapIncludingTail) s, occluded draws \(pattern.occludedDraws)/\(ticks)")
            let asset = AVURLAsset(url: saved.url)
            guard let track = try await asset.loadTracks(withMediaType: .video).first else {
                throw CaptureIssue.invalidMovie
            }
            let reader = try AVAssetReader(asset: asset)
            let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
            ])
            output.alwaysCopiesSampleData = false
            guard reader.canAdd(output) else { throw CaptureIssue.invalidMovie }
            reader.add(output)
            guard reader.startReading() else { throw CaptureIssue.invalidMovie }
            var lastPTS = -1.0
            var cadence = MotionCadence()
            while let pts = autoreleasepool(invoking: {
                output.copyNextSampleBuffer().map { CMSampleBufferGetPresentationTimeStamp($0).seconds }
            }) {
                try cadence.add(pts)
                lastPTS = pts
            }
            let frames = cadence.frames
            let gap = cadence.longestGap(through: info.duration)
            print("Pattern updates \(ticks), decoded frames \(frames), longest gap \(gap) s")
            if staticPattern {
                // The container duration alone may include an empty trailing edit.
                print("Last decoded timestamp \(lastPTS) s")
                guard reader.status == .completed, info.audioTracks == 0,
                      lastPTS >= Double(seconds) - 0.5, abs(info.duration - lastPTS) < 0.25 else {
                    throw CaptureIssue.invalidMovie
                }
                continue
            }
            if gap > MotionCadence.maximumGap {
                sparse.append("\(preset.label)@\(rate.rawValue) exceeded the moving-pattern gap limit with \(gap) s")
            }
            // A full-duration container can conceal a nearly empty video track.
            // This motion check applies to this changing fixture only. Static user
            // recordings legitimately have variable frame rates.
            guard reader.status == .completed, info.duration >= Double(seconds) - 0.5,
                  info.audioTracks == 0, frames > 0 else { throw CaptureIssue.invalidMovie }
            // Report the whole matrix, even when an earlier preset was sparse.
            // Half the requested cadence is a smoke floor, not rate certification.
            let minimum = seconds * rate.rawValue / 2
            if min(ticks, frames) < minimum {
                sparse.append("\(preset.label)@\(rate.rawValue) drew \(ticks), decoded \(frames), minimum \(minimum)")
            }
        }
        guard sparse.isEmpty else {
            throw CaptureIssue.recording("Sparse motion in the generated window. " + sparse.joined(separator: ", "))
        }
    }

    private static func exercise(_ capture: CaptureCoordinator, mode: CaptureMode, preset: VideoPreset,
                                 rate: FrameRate, seconds: Int, folder: URL) async throws -> CapturedMedia {
        let options = RecordingOptions(preset: preset, frameRate: rate, systemAudio: false, microphone: false, cursor: false)
        let request = CaptureRequest(mode: mode, target: .window, folder: folder, video: options)
        var phases: [CapturePhase] = []
        var stop: Task<Void, Never>?
        defer {
            stop?.cancel()
            capture.changed = nil
            capture.completed = nil
        }
        capture.changed = { [weak capture] in
            guard let capture, phases.last != capture.phase else { return }
            phases.append(capture.phase)
            guard capture.phase == .recording else { return }
            stop = Task { @MainActor in
                do { try await Task.sleep(for: .seconds(seconds)) } catch { return }
                print("Live \(capture.progress.clock), \(capture.progress.bytes) bytes")
                capture.stop()
                capture.stop()
            }
        }
        let saved: CapturedMedia = try await withCheckedThrowingContinuation { waiting in
            capture.completed = { result, _, warning in
                if let warning { print("During finalization: \(warning)") }
                waiting.resume(with: result ?? .failure(CancellationError()))
            }
            guard capture.start(request) else {
                waiting.resume(throwing: CaptureIssue.recording("The previous session did not return to idle."))
                return
            }
            precondition(!capture.start(request), "A duplicate request was accepted.")
        }
        let expected: [CapturePhase] = mode == .screenshot
            ? [.preparing, .selecting, .saving, .idle]
            : [.preparing, .selecting, .starting, .recording, .finalizing, .idle]
        guard phases == expected, capture.latest == saved else {
            throw CaptureIssue.recording("Unexpected capture lifecycle: \(phases)")
        }
        return saved
    }

    /// Only include this process's test window. Do not fall back to an unfiltered display.
    private static func checkRegion(window: NSWindow, source: SCWindow, available: SCShareableContent,
                                    folder: URL, store: MediaStore) async throws {
        guard let screen = window.screen, let id = screen.displayID,
              let display = available.displays.first(where: { $0.displayID == id }) else {
            print("Region check skipped. The process-only content list did not include a display.")
            return
        }
        let frame = window.frame.intersection(screen.frame)
        guard frame.width >= 320, frame.height >= 220,
              frame.maxY == window.frame.maxY, frame.minX == window.frame.minX else {
            print("Region check skipped. The upper-left marker is outside this display.")
            return
        }
        let filter = SCContentFilter(display: display, including: [source])
        filter.includeMenuBar = false
        let selection = CGRect(x: frame.minX + 12, y: frame.maxY - 200, width: 300, height: 188)
        let region = try DisplayRegion(displayID: id, screenFrame: screen.frame,
                                       globalSelection: selection, scale: screen.backingScaleFactor)
        let target = try ResolvedTarget(filter: filter, region: region, displayID: id)
        let image = try await ScreenshotEngine().capture(target)
        let result = try await store.savePNG(image, in: folder)
        let bitmap = NSBitmapImageRep(cgImage: image)
        func yellow(_ x: CGFloat, _ y: CGFloat) -> Bool {
            let scale = screen.backingScaleFactor
            guard let color = bitmap.colorAt(x: Int(x * scale), y: Int(y * scale))?.usingColorSpace(.sRGB) else {
                return false
            }
            // Allow display-profile conversion while requiring a strong yellow signal.
            let bright = min(color.redComponent, color.greenComponent)
            return bright > 0.75 && bright - color.blueComponent > 0.45
        }
        // Both outer edges of the 64-point marker should now be exactly 52 points
        // from the origin. A swapped Y axis, missed offset, or full-image fit will fail.
        guard yellow(30, 30), yellow(51, 51), !yellow(53, 30), !yellow(30, 53) else {
            throw CaptureIssue.recording("The crop did not place the marker at the expected coordinates.")
        }
        print("Region PNG \(result.pixels), verified upper-left marker at \(screen.backingScaleFactor)×.")
    }
}

// This budget only applies to the constantly moving probe window. A real
// recording of a static window can legitimately have long frame intervals.
private struct MotionCadence {
    static let maximumGap = 0.5
    private(set) var frames = 0
    private var previous = 0.0
    private var largest = 0.0

    mutating func add(_ seconds: Double) throws {
        guard seconds.isFinite, seconds >= previous else { throw CaptureIssue.invalidMovie }
        largest = max(largest, seconds - previous)
        previous = seconds
        frames += 1
    }

    func longestGap(through duration: Double) -> Double {
        max(largest, duration - previous)
    }
}
