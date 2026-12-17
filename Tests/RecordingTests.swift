import XCTest
@preconcurrency import AVFoundation
import ScreenCaptureKit
@testable import SnapShadows

final class RecordingTests: XCTestCase {
    func testCadenceRequiresMotionOnBothSidesOfAPause() {
        var cadence = FrameCadence()
        for i in 0...8 { cadence.accept(Double(i) / 30) }
        for time in [Double.nan, 0, 0.1, 3, 3.01] { cadence.accept(time) }
        XCTAssertFalse(cadence.possibleGap)
        for i in 1...8 { cadence.accept(3 + Double(i) / 30) }
        XCTAssertTrue(cadence.possibleGap)
        var still = FrameCadence()
        for time in [0.0, 1, 5, 12, 13, 13.01, 13.02, 13.03, 13.04, 13.05] { still.accept(time) }
        XCTAssertFalse(still.possibleGap)
    }

    @MainActor
    func testSilentWriterWithoutAFrameNeverReportsSuccess() async throws {
        let folder = try TestFolder.make()
        defer { try? FileManager.default.removeItem(at: folder) }
        let sink = try SilentMovieSink(url: folder.appendingPathComponent("empty.mov"),
            size: .init(width: 320, height: 240), fps: 30,
            started: { XCTFail("No frames arrived") }, failed: { _ in XCTFail("Unexpected stream callback") })
        let result = await withCheckedContinuation { continuation in
            sink.finish { continuation.resume(returning: $0) }
        }
        XCTAssertThrowsError(try result.get())
        XCTAssertEqual(sink.status.bytes, 0)
        sink.closePreservingMedia()
        sink.queue.sync {}
    }

    @MainActor
    func testTimeoutCleanupPreservesDecodableStagingFile() async throws {
        let folder = try TestFolder.make()
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("timeout.partial.mov")
        let size = PixelSize(width: 320, height: 240)
        let sink = try SilentMovieSink(url: url, size: size, fps: 30, started: {},
                                       failed: { error in XCTFail(error.localizedDescription) })
        try appendFixture(to: sink)
        sink.closePreservingMedia()
        sink.closePreservingMedia()
        sink.queue.sync {}
        for _ in 0..<100 {
            if (try? await MovieInspector.inspect(url, expected: size, expectsAudio: false)) != nil { return }
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTFail("Timed-out frames must remain decodable for recovery")
    }

    private func appendFixture(to sink: SilentMovieSink) throws {
        try sink.queue.sync {
            var buffer: CVPixelBuffer?
            let created = CVPixelBufferCreate(nil, 320, 240, kCVPixelFormatType_32BGRA, nil, &buffer)
            XCTAssertEqual(created, kCVReturnSuccess)
            let image = try XCTUnwrap(buffer)
            CVPixelBufferLockBaseAddress(image, [])
            memset(CVPixelBufferGetBaseAddress(image), 0, CVPixelBufferGetDataSize(image))
            CVPixelBufferUnlockBaseAddress(image, [])
            var description: CMVideoFormatDescription?
            let described = CMVideoFormatDescriptionCreateForImageBuffer(allocator: nil, imageBuffer: image,
                                                                        formatDescriptionOut: &description)
            XCTAssertEqual(described, noErr)
            var timing = CMSampleTimingInfo(duration: CMTime(value: 1, timescale: 30),
                                            presentationTimeStamp: .zero, decodeTimeStamp: .invalid)
            var sample: CMSampleBuffer?
            let ready = CMSampleBufferCreateReadyWithImageBuffer(allocator: nil, imageBuffer: image,
                formatDescription: try XCTUnwrap(description), sampleTiming: &timing, sampleBufferOut: &sample)
            XCTAssertEqual(ready, noErr)
            let frame = try XCTUnwrap(sample)
            sink.appendFrame(frame)
            sink.appendFrame(frame) // A duplicate timestamp must not poison the writer.
        }
    }

    @MainActor
    func testDisconnectDoesNotExtendStillFrameThroughFailedRestart() async throws {
        let folder = try TestFolder.make()
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("interrupted.mov")
        let size = PixelSize(width: 320, height: 240)
        let sink = try SilentMovieSink(url: url, size: size, fps: 30, started: {},
                                       failed: { error in XCTFail(error.localizedDescription) })
        try appendFixture(to: sink)
        sink.disconnected(ObjectIdentifier(sink), at: CMTime(value: 2, timescale: 1))
        let result = await withCheckedContinuation { continuation in
            sink.finish { continuation.resume(returning: $0) }
        }
        try result.get()
        let movie = try await MovieInspector.inspect(url, expected: size, expectsAudio: false)
        XCTAssertEqual(movie.duration, 2, accuracy: 0.05)
    }

    func testOnlyOneReconnectForAnActiveConnectionInterruption() {
        func error(_ code: SCStreamError.Code) -> NSError {
            NSError(domain: SCStreamErrorDomain, code: code.rawValue)
        }
        let dropped = error(.failedApplicationConnectionInterrupted)
        var gate = RecordingGate()
        XCTAssertFalse(gate.claimReconnect(dropped))
        _ = gate.streamReady()
        _ = gate.outputReady()
        XCTAssertFalse(gate.claimReconnect(error(.userStopped)))
        XCTAssertFalse(gate.claimReconnect(error(.userDeclined)))
        XCTAssertFalse(gate.claimReconnect(error(.systemStoppedStream)))
        XCTAssertFalse(gate.claimReconnect(NSError(domain: "Unrelated", code: dropped.code)))
        var stopping = gate
        XCTAssertTrue(stopping.requestStop())
        XCTAssertFalse(stopping.claimReconnect(dropped))
        XCTAssertTrue(gate.claimReconnect(dropped))
        XCTAssertFalse(gate.claimReconnect(dropped))
    }

    func testStopDuringStartupOnlySendsOneStop() {
        var gate = RecordingGate()
        XCTAssertFalse(gate.requestStop())
        XCTAssertFalse(gate.outputReady())
        XCTAssertTrue(gate.streamReady())
        XCTAssertFalse(gate.requestStop())
        XCTAssertFalse(gate.streamReady())
        XCTAssertTrue(gate.finish())
        XCTAssertFalse(gate.finish())
    }

    func testOutputMayStartBeforeStreamCallback() {
        var gate = RecordingGate()
        XCTAssertTrue(gate.outputReady())
        XCTAssertFalse(gate.outputReady())
        XCTAssertFalse(gate.streamReady())
        XCTAssertTrue(gate.requestStop())
        XCTAssertFalse(gate.requestStop())
        XCTAssertTrue(gate.finish())
    }

    func testTerminalFailureSuppressesLateCallbacks() {
        var gate = RecordingGate()
        XCTAssertTrue(gate.finish())
        XCTAssertFalse(gate.outputReady())
        XCTAssertFalse(gate.requestStop())
        XCTAssertFalse(gate.streamReady())
    }

    @MainActor
    func testTruncatedMovieCannotPassValidation() async throws {
        let folder = try TestFolder.make()
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("invalid.mov")
        try Data([0, 0, 0, 20, 0x66, 0x74, 0x79, 0x70]).write(to: url)
        do {
            _ = try await MovieInspector.inspect(url, expected: .init(width: 100, height: 100),
                                                 expectsAudio: false)
            XCTFail("Invalid media should never be marked as complete")
        } catch { XCTAssertTrue(FileManager.default.fileExists(atPath: url.path)) }
    }
}
