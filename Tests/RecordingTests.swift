import XCTest
@testable import SnapShadows

final class RecordingTests: XCTestCase {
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
