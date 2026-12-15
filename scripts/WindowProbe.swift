// Integration test executable. It only ever targets its own generated window.
// The normal app build does not include this file.
import AppKit
import AVFoundation
@preconcurrency import ScreenCaptureKit

private final class Pattern: NSView {
    var tick = 0 { didSet { needsDisplay = true } }
    override var isOpaque: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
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
        let shot = try await ScreenshotEngine().capture(resolved)
        let still = try await store.savePNG(shot, in: folder)
        print("PNG \(still.pixels), \(still.byteCount) bytes")
        guard still.pixels == resolved.pixels else { throw CaptureIssue.pngEncoding }

        let animation = Task { @MainActor in
            while !Task.isCancelled {
                pattern.tick += 1
                pattern.displayIfNeeded()
                do { try await Task.sleep(for: .milliseconds(32)) } catch { return }
            }
        }
        defer { animation.cancel() }

        for preset in VideoPreset.allCases {
            let session = DirectRecorder()
            let partial = StagedFile(folder: folder, mode: .recording)
            let options = RecordingOptions(preset: preset, systemAudio: false, microphone: false, cursor: false)
            let info = try await session.record(target: resolved, options: options, file: partial) {
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(preset == .fullHD ? 5 : 3))
                    print("Live \(session.status.clock), \(session.status.bytes) bytes")
                    session.stop()
                    session.stop()
                }
            } finalizing: { warning in
                if let warning { print("During finalization: \(warning)") }
            }
            let saved = try await store.finish(partial, movie: info)
            print("MOV \(saved.pixels), \(String(format: "%.3f", info.duration)) s, \(info.nominalFPS) nominal FPS, \(info.audioTracks) audio tracks, \(saved.byteCount) bytes")
            guard info.duration >= 1, info.audioTracks == 0 else { throw CaptureIssue.invalidMovie }
        }
    }
}
