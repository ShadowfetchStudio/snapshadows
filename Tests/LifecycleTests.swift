import XCTest
@testable import SnapShadows

final class LifecycleTests: XCTestCase {
    func testCancellationCanBeFollowedByAnotherCapture() throws {
        var state = CaptureLifecycle()
        let old = try XCTUnwrap(state.begin(.screenshot))
        XCTAssertNil(state.begin(.recording))
        XCTAssertTrue(state.transition(.selecting, for: old))
        XCTAssertTrue(state.transition(.countdown(3), for: old))
        XCTAssertTrue(state.phase.isCancellable)
        XCTAssertTrue(state.finish(old))
        let new = try XCTUnwrap(state.begin(.recording))
        XCTAssertFalse(state.transition(.selecting, for: old))
        XCTAssertFalse(state.finish(old))
        XCTAssertTrue(state.transition(.selecting, for: new))
    }

    func testModeAndCountdownAreEnforced() throws {
        var state = CaptureLifecycle()
        let id = try XCTUnwrap(state.begin(.screenshot))
        XCTAssertFalse(state.transition(.saving, for: id))
        XCTAssertTrue(state.transition(.selecting, for: id))
        XCTAssertFalse(state.transition(.starting, for: id))
        XCTAssertFalse(state.transition(.countdown(0), for: id))
        XCTAssertTrue(state.transition(.countdown(2), for: id))
        XCTAssertFalse(state.transition(.saving, for: id))
        XCTAssertTrue(state.transition(.countdown(1), for: id))
        XCTAssertTrue(state.transition(.saving, for: id))
        XCTAssertFalse(state.phase.isCancellable)
        XCTAssertTrue(state.finish(id))
        XCTAssertEqual(state.phase, .idle)
    }

    func testDuplicateStartAndStopAreRejected() throws {
        var state = CaptureLifecycle()
        let id = try XCTUnwrap(state.begin(.recording))
        XCTAssertTrue(state.transition(.selecting, for: id))
        XCTAssertFalse(state.transition(.saving, for: id))
        XCTAssertTrue(state.transition(.starting, for: id))
        XCTAssertTrue(state.transition(.recording, for: id))
        XCTAssertFalse(state.transition(.recording, for: id))
        XCTAssertTrue(state.transition(.finalizing, for: id))
        XCTAssertFalse(state.transition(.finalizing, for: id))
        XCTAssertNil(state.begin(.screenshot))
        XCTAssertTrue(state.finish(id))
        XCTAssertFalse(state.finish(id))
    }

    func testStopBeforeStartCallbackAndTimeFormatting() throws {
        var state = CaptureLifecycle()
        let id = try XCTUnwrap(state.begin(.recording))
        XCTAssertTrue(state.transition(.selecting, for: id))
        XCTAssertTrue(state.transition(.starting, for: id))
        XCTAssertTrue(state.transition(.finalizing, for: id))
        XCTAssertFalse(state.transition(.recording, for: id))
        XCTAssertEqual(RecordingStatus.timestamp(.nan), "00:00")
        XCTAssertEqual(RecordingStatus.timestamp(65.9), "01:05")
        XCTAssertEqual(RecordingStatus.timestamp(3601), "01:00:01")
    }
}
