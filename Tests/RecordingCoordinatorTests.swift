import AppKit
import ScreenCaptureKit
import XCTest
@testable import SnapShadows

/// Stands in for ScreenCaptureKit's recorder so the coordinator's recording lifecycle can be
/// driven without screen access. The staged file is written like a real recorder writes it.
@MainActor
private final class ScriptedSession: RecordingSession {
    var status = RecordingStatus(elapsed: 1, bytes: 3)
    var startsAtOnce = true
    var failure: Error?
    private(set) var stops = 0
    private(set) var file: StagedFile?
    private var started: (@MainActor () -> Void)?
    private var finalizing: (@MainActor (String?) -> Void)?
    private var waiting: CheckedContinuation<MovieInfo, Error>?
    var onRecord: ((ScriptedSession) -> Void)?
    private var stopRequested = false

    func record(target: ResolvedTarget, options: RecordingOptions, file: StagedFile,
                started: @escaping @MainActor () -> Void,
                finalizing: @escaping @MainActor (String?) -> Void) async throws -> MovieInfo {
        self.file = file
        self.started = started
        self.finalizing = finalizing
        try Data(repeating: 7, count: 64).write(to: file.url)
        return try await withCheckedThrowingContinuation { continuation in
            waiting = continuation
            if startsAtOnce { started() }
            onRecord?(self)
            // Like DirectRecorder, honor a stop that arrived before the recorder was running.
            if stopRequested { complete() }
        }
    }

    func begin() { started?() }

    /// What ScreenCaptureKit does when the stream stops on its own, e.g. after access was revoked.
    func interrupt(_ notice: String) {
        finalizing?(notice)
        stop()
    }

    func stop() {
        stops += 1
        stopRequested = true
        finalizing?(nil)
        complete()
    }

    private func complete() {
        let continuation = waiting
        waiting = nil
        if let failure, let file {
            continuation?.resume(throwing: file.preserving(failure))
        } else {
            continuation?.resume(returning: MovieInfo(pixels: .init(width: 1920, height: 1080), duration: 1,
                                                      audioTracks: 0, nominalFPS: 60))
        }
    }
}

@MainActor
private final class ImmediateTarget: TargetSelecting {
    let target: ResolvedTarget
    init(_ target: ResolvedTarget) { self.target = target }
    func select(_ request: CaptureRequest) async throws -> ResolvedTarget { target }
    func cancel() {}
    func cleanUp() {}
}

@MainActor
private final class Allowed: PermissionChecking {
    func authorize(_ request: CaptureRequest) async throws {}
}

@MainActor
private final class SpyPowerActivity: PowerActivity {
    private(set) var begins = 0
    private(set) var ends = 0
    private(set) var active = false

    func begin() {
        begins += 1
        active = true
    }

    func end() {
        if active { ends += 1 }
        active = false
    }
}

@MainActor
private struct SolidScreenshot: ScreenshotCapturing {
    func capture(_ target: ResolvedTarget) async throws -> CGImage {
        let context = CGContext(data: nil, width: target.pixels.width, height: target.pixels.height,
                                bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.setFillColor(red: 0.2, green: 0.6, blue: 0.3, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: target.pixels.width, height: target.pixels.height))
        return context.makeImage()!
    }
}

/// Free space as the volume would report it, changed by the test while a recording runs.
private final class Volume: @unchecked Sendable {
    private let lock = NSLock()
    private var bytes: Int64
    private(set) var reads = 0
    init(_ bytes: Int64) { self.bytes = bytes }
    func set(_ value: Int64) { lock.withLock { bytes = value } }
    func available(_ url: URL) -> Int64? { lock.withLock { reads += 1; return bytes } }
}

private struct Run {
    let result: Result<CapturedMedia, Error>?
    let warning: String?
    let phases: [CapturePhase]
}

final class RecordingCoordinatorTests: XCTestCase {
    private static let gib: Int64 = 1 << 30

    @MainActor
    private func record(_ capture: CaptureCoordinator, _ request: CaptureRequest,
                        whenRecording: @escaping (CaptureCoordinator) -> Void = { _ in }) async -> Run {
        var phases: [CapturePhase] = []
        capture.changed = { [weak capture] in
            guard let capture, phases.last != capture.phase else { return }
            phases.append(capture.phase)
            if capture.phase == .recording { whenRecording(capture) }
        }
        return await withCheckedContinuation { (waiting: CheckedContinuation<Run, Never>) in
            capture.completed = { result, _, warning in
                waiting.resume(returning: Run(result: result, warning: warning, phases: phases))
            }
            XCTAssertTrue(capture.start(request))
        }
    }

    private func target(displayID: CGDirectDisplayID? = nil, windowID: CGWindowID? = nil) -> ResolvedTarget {
        ResolvedTarget(filter: SCContentFilter(), pixels: PixelSize(width: 1920, height: 1080),
                       displayID: displayID, windowID: windowID)
    }

    private func request(_ folder: URL, mode: CaptureMode = .recording, target: CaptureTarget = .display) -> CaptureRequest {
        CaptureRequest(mode: mode, target: target, folder: folder,
                       video: RecordingOptions(preset: .fullHD, frameRate: .sixty))
    }

    /// Lists every file left in the folder, so a test can prove nothing was lost or left staged.
    private func contents(_ folder: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted()
    }

    @MainActor
    func testAudioProgressWarningLeavesStopAvailableAndClearsOnGrowth() async throws {
        let folder = try TestFolder.make()
        defer { try? FileManager.default.removeItem(at: folder) }
        let session = ScriptedSession()
        let capture = CaptureCoordinator(permissions: Allowed(), selector: ImmediateTarget(target()),
                                         store: MediaStore(capacity: { _ in 4 * Self.gib }), makeSession: { session })
        let request = CaptureRequest(mode: .recording, target: .display, folder: folder,
                                     video: RecordingOptions(systemAudio: true))
        XCTAssertTrue(capture.start(request))
        defer { capture.stop() }
        let deadline = SuspendingClock.now.advanced(by: .seconds(18))
        while !capture.progress.isStalled && SuspendingClock.now < deadline {
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTAssertTrue(capture.progress.isStalled)
        XCTAssertEqual(session.stops, 0)
        XCTAssertTrue(capture.canStop)
        session.status.bytes += 512
        let resumed = SuspendingClock.now.advanced(by: .seconds(3))
        while capture.progress.isStalled && SuspendingClock.now < resumed {
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTAssertFalse(capture.progress.isStalled)
        XCTAssertNil(capture.interruption)
        await withCheckedContinuation { done in
            capture.completed = { _, _, warning in
                XCTAssertNil(warning)
                done.resume()
            }
            capture.stop()
        }
        XCTAssertEqual(session.stops, 1)
    }

    @MainActor
    func testLowDiskDuringARecordingStopsAndSavesWhatWasRecorded() async throws {
        let folder = try TestFolder.make()
        defer { try? FileManager.default.removeItem(at: folder) }
        let volume = Volume(4 * Self.gib)
        let store = MediaStore(capacity: { volume.available($0) })
        let session = ScriptedSession()
        let capture = CaptureCoordinator(permissions: Allowed(), selector: ImmediateTarget(target(displayID: 1)),
                                         store: store, makeSession: { session })
        let run = await record(capture, request(folder)) { _ in
            // The disk fills while recording, below the 128 MiB needed to finish the movie.
            volume.set(100 << 20)
        }
        guard case .success(let media) = run.result else { return XCTFail("\(String(describing: run.result))") }
        XCTAssertEqual(run.warning, CaptureIssue.insufficientDisk.errorDescription)
        XCTAssertEqual(run.phases, [.preparing, .selecting, .starting, .recording, .finalizing, .idle])
        XCTAssertEqual(session.stops, 1)
        XCTAssertEqual(try contents(folder), [media.url.lastPathComponent], "Saved, and no staged file left")
        XCTAssertTrue(capture.isIdle)
    }

    @MainActor
    func testSaveDriveDisconnectedDuringARecordingStopsWithAPlainReason() async throws {
        let folder = try TestFolder.make()
        defer { try? FileManager.default.removeItem(at: folder) }
        let gone = Volume(4 * Self.gib)
        let store = MediaStore(capacity: { url in
            // The volume answers until it is pulled out, then reads fail like a missing file.
            if gone.available(url) == 0 { throw CocoaError(.fileReadNoSuchFile) }
            return 4 * Self.gib
        })
        let session = ScriptedSession()
        let capture = CaptureCoordinator(permissions: Allowed(), selector: ImmediateTarget(target(displayID: 1)),
                                         store: store, makeSession: { session })
        let run = await record(capture, request(folder)) { _ in gone.set(0) }
        XCTAssertEqual(run.warning, CaptureIssue.notWritable.errorDescription)
        XCTAssertEqual(session.stops, 1)
        XCTAssertTrue(capture.isIdle)
    }

    @MainActor
    func testClosedWindowOrDisconnectedDisplayStopsAndSaves() async throws {
        let folder = try TestFolder.make()
        defer { try? FileManager.default.removeItem(at: folder) }
        // A window number that no process owns: the watcher sees it disappear.
        let session = ScriptedSession()
        let window = CaptureCoordinator(permissions: Allowed(), selector: ImmediateTarget(target(windowID: 0x7FFF_FFF0)),
                                        store: MediaStore(capacity: { _ in 4 * Self.gib }), makeSession: { session })
        let closed = await record(window, request(folder, target: .window))
        XCTAssertEqual(closed.warning, "The recorded window closed.")
        XCTAssertNotNil(try? closed.result?.get())

        // A display that is not connected: the screen-change notification stops the recording.
        let display = CaptureCoordinator(permissions: Allowed(), selector: ImmediateTarget(target(displayID: 0xDEAD_0001)),
                                         store: MediaStore(capacity: { _ in 4 * Self.gib }),
                                         makeSession: { ScriptedSession() })
        let unplugged = await record(display, request(folder)) { capture in
            capture.screensChanged()
        }
        XCTAssertEqual(unplugged.warning, "The selected display disconnected.")
        XCTAssertNotNil(try? unplugged.result?.get())
        XCTAssertEqual(try contents(folder).filter(StagedFile.isStagedName), [])
    }

    /// Hiding the app (Command-H) or ordering a window out removes it from the on-screen
    /// list while the window still exists. Round 12 measured the old check stopping such a
    /// recording within two seconds as "The recorded window closed."
    @MainActor
    func testHiddenWindowKeepsRecordingUntilStop() async throws {
        let folder = try TestFolder.make()
        defer { try? FileManager.default.removeItem(at: folder) }
        let hidden = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 120, height: 80), styleMask: .borderless,
                              backing: .buffered, defer: false)
        hidden.isReleasedWhenClosed = false
        hidden.orderBack(nil)
        hidden.orderOut(nil)
        defer { hidden.close() }
        let session = ScriptedSession()
        let capture = CaptureCoordinator(permissions: Allowed(),
                                         selector: ImmediateTarget(target(windowID: CGWindowID(hidden.windowNumber))),
                                         store: MediaStore(capacity: { _ in 4 * Self.gib }), makeSession: { session })
        let run = await record(capture, request(folder, target: .window)) { capture in
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(2600))
                capture.stop()
            }
        }
        XCTAssertNil(run.warning, "A hidden window was reported as closed and its recording stopped")
        XCTAssertNotNil(try? run.result?.get())
    }

    @MainActor
    func testSystemStorageStopPreservesWarningAndNextRecordingStartsClean() async throws {
        let folder = try TestFolder.make()
        defer { try? FileManager.default.removeItem(at: folder) }
        let stopped = ScriptedSession()
        let retry = ScriptedSession()
        let capture = CaptureCoordinator(permissions: Allowed(), selector: ImmediateTarget(target(displayID: 1)),
                                         store: MediaStore(capacity: { _ in 256 * Self.gib }),
                                         makeSession: { stopped.file == nil ? stopped : retry })
        let error = NSError(domain: SCStreamErrorDomain, code: -3822)
        let notice = CaptureIssue.explaining(error).localizedDescription
        let first = await record(capture, request(folder)) { _ in stopped.interrupt(notice) }
        let saved = try XCTUnwrap(first.result?.get())
        XCTAssertEqual(first.warning, CaptureIssue.lowSystemStorage.errorDescription)
        XCTAssertEqual(stopped.stops, 1)
        XCTAssertTrue(capture.isIdle)
        let next = await record(capture, request(folder)) { $0.stop() }
        let second = try XCTUnwrap(next.result?.get())
        XCTAssertNil(next.warning)
        XCTAssertNotEqual(saved.url, second.url)
        XCTAssertEqual(try Data(contentsOf: saved.url), Data(repeating: 7, count: 64))
        XCTAssertEqual(try contents(folder), [saved.url.lastPathComponent, second.url.lastPathComponent].sorted())
        XCTAssertTrue(capture.isIdle)
    }

    @MainActor
    func testScreenAccessRevokedMidRecordingExplainsAndKeepsTheFile() async throws {
        let folder = try TestFolder.make()
        defer { try? FileManager.default.removeItem(at: folder) }
        // ScreenCaptureKit's own wording, as reported when access is withdrawn.
        let declined = NSError(domain: SCStreamErrorDomain, code: SCStreamError.Code.userDeclined.rawValue,
                               userInfo: [NSLocalizedDescriptionKey: "The user declined TCCs for application, window, display capture"])
        XCTAssertEqual(CaptureIssue.explaining(declined) as? CaptureIssue, .screenPermission)
        // Observed in a 24-minute endurance run: replayd stopped the stream with -3822 while the
        // startup disk was purging, with hundreds of GB free on the recording volume.
        let full = NSError(domain: SCStreamErrorDomain, code: -3822, userInfo: [NSLocalizedDescriptionKey: "Unknown stream error"])
        XCTAssertEqual(CaptureIssue.explaining(full) as? CaptureIssue, .lowSystemStorage)
        let system = NSError(domain: SCStreamErrorDomain, code: SCStreamError.Code.systemStoppedStream.rawValue)
        XCTAssertEqual(CaptureIssue.explaining(system) as? CaptureIssue, .systemStopped)
        let other = NSError(domain: SCStreamErrorDomain, code: SCStreamError.Code.userStopped.rawValue)
        XCTAssertEqual((CaptureIssue.explaining(other) as NSError).code, other.code)
        XCTAssertEqual((CaptureIssue.explaining(CocoaError(.fileNoSuchFile)) as? CocoaError)?.code, .fileNoSuchFile)
        // What SCRecordingOutput reports when its writer fails, seen when the save drive was pulled
        // out and when the disk filled before the low-disk stop.
        let unwritten = NSError(domain: "com.apple.ReplayKit.RPRecordingErrorDomain", code: -5822,
                                userInfo: [NSLocalizedDescriptionKey: "Failed due to failure to process first sample buffer"])
        XCTAssertEqual(CaptureIssue.explaining(unwritten) as? CaptureIssue, .movieNotWritten)

        // The stream stops on its own and the recorder still finalizes: the movie is saved with a notice.
        let saved = ScriptedSession()
        let capture = CaptureCoordinator(permissions: Allowed(), selector: ImmediateTarget(target(displayID: 1)),
                                         store: MediaStore(capacity: { _ in 4 * Self.gib }), makeSession: { saved })
        let notice = CaptureIssue.explaining(declined).localizedDescription
        let run = await record(capture, request(folder)) { _ in saved.interrupt(notice) }
        XCTAssertEqual(run.warning, CaptureIssue.screenPermission.errorDescription)
        XCTAssertNotNil(try? run.result?.get())

        // The recorder fails instead: the partial movie stays where it is and the error points to it.
        let failed = ScriptedSession()
        failed.failure = CaptureIssue.explaining(declined)
        let broken = CaptureCoordinator(permissions: Allowed(), selector: ImmediateTarget(target(displayID: 1)),
                                        store: MediaStore(capacity: { _ in 4 * Self.gib }), makeSession: { failed })
        let lost = await record(broken, request(folder)) { _ in failed.interrupt(notice) }
        guard case .failure(let error) = lost.result, let issue = error as? CaptureIssue,
              let partial = issue.recoveryURL else { return XCTFail("\(String(describing: lost.result))") }
        XCTAssertTrue(issue.errorDescription?.hasPrefix(CaptureIssue.screenPermission.errorDescription!) == true)
        XCTAssertTrue(FileManager.default.fileExists(atPath: partial.path), "Never delete the partial recording")
        XCTAssertEqual(partial.lastPathComponent, failed.file?.url.lastPathComponent)
        XCTAssertTrue(broken.isIdle)
    }

    /// Start, stop and cancel in quick succession at every phase, mixing screenshots in.
    @MainActor
    func testRapidStartStopAndCaptureSpamAlwaysReturnToIdle() async throws {
        let folder = try TestFolder.make()
        defer { try? FileManager.default.removeItem(at: folder) }
        var sessions: [ScriptedSession] = []
        let capture = CaptureCoordinator(permissions: Allowed(), selector: ImmediateTarget(target(displayID: 1)),
                                         screenshot: SolidScreenshot(),
                                         store: MediaStore(capacity: { _ in 4 * Self.gib }),
                                         makeSession: {
                                             let session = ScriptedSession()
                                             session.startsAtOnce = sessions.count % 3 != 0
                                             sessions.append(session)
                                             return session
                                         })
        var saved = 0, cancelled = 0
        for cycle in 0..<36 {
            let mode: CaptureMode = cycle % 4 == 3 ? .screenshot : .recording
            var phases: [CapturePhase] = []
            capture.changed = { [weak capture] in
                guard let capture, phases.last != capture.phase else { return }
                phases.append(capture.phase)
                switch (cycle % 3, capture.phase) {
                case (0, .preparing), (1, .selecting): capture.cancel()
                case (_, .starting), (_, .recording):
                    // Duplicate stops, as from the hotkey and the menu together, must be harmless.
                    capture.stop()
                    capture.stop()
                    // A recorder that had not started yet still finishes once it is told to stop.
                    if let last = sessions.last, !last.startsAtOnce { last.begin() }
                default: break
                }
                if capture.phase != .idle {
                    XCTAssertFalse(capture.start(self.request(folder)), "Only one capture at a time")
                }
            }
            let result = await withCheckedContinuation { (waiting: CheckedContinuation<Result<CapturedMedia, Error>?, Never>) in
                capture.completed = { result, _, _ in waiting.resume(returning: result) }
                XCTAssertTrue(capture.start(request(folder, mode: mode)))
            }
            switch result {
            case .success: saved += 1
            case nil: cancelled += 1
            case .failure(let error): XCTFail("Cycle \(cycle): \(error)")
            }
            XCTAssertTrue(capture.isIdle)
            XCTAssertNil(capture.request)
        }
        XCTAssertEqual(saved + cancelled, 36)
        XCTAssertGreaterThan(saved, 0)
        XCTAssertGreaterThan(cancelled, 0)
        XCTAssertTrue(sessions.allSatisfy { $0.stops <= 1 }, "\(sessions.map(\.stops))")
        let files = try contents(folder)
        XCTAssertEqual(files.filter(StagedFile.isStagedName), [], "Every finished capture was published")
        XCTAssertEqual(files.count, saved)
    }

    /// R2-D5: Recordings must hold an idle-sleep prevention activity while recording
    /// and always release it on stop, interruption, or failure.
    @MainActor
    func testRecordingHoldsAndReleasesPowerActivityAcrossStopAndFailure() async throws {
        let folder = try TestFolder.make()
        defer { try? FileManager.default.removeItem(at: folder) }

        let spy = SpyPowerActivity()
        let session = ScriptedSession()
        var activeDuringRecording = false
        let capture = CaptureCoordinator(permissions: Allowed(), selector: ImmediateTarget(target(displayID: 1)),
                                         store: MediaStore(capacity: { _ in 4 * Self.gib }),
                                         makeSession: { session }, activity: spy)
        let run = await record(capture, request(folder)) { coordinator in
            activeDuringRecording = spy.active
            coordinator.stop()
        }
        XCTAssertNotNil(try? run.result?.get())
        XCTAssertTrue(activeDuringRecording, "Power activity must be active during recording")
        XCTAssertFalse(spy.active, "Power activity must be released after recording finishes")
        XCTAssertEqual(spy.begins, 1)
        XCTAssertEqual(spy.ends, 1)

        // Also verify release on failure.
        let failing = ScriptedSession()
        failing.failure = CaptureIssue.movieNotWritten
        let failSpy = SpyPowerActivity()
        let broken = CaptureCoordinator(permissions: Allowed(), selector: ImmediateTarget(target(displayID: 1)),
                                        store: MediaStore(capacity: { _ in 4 * Self.gib }),
                                        makeSession: { failing }, activity: failSpy)
        let failedRun = await record(broken, request(folder)) { coordinator in
            coordinator.stop()
        }
        if case .failure = failedRun.result {
            XCTAssertFalse(failSpy.active)
            XCTAssertEqual(failSpy.begins, 1)
            XCTAssertEqual(failSpy.ends, 1)
        } else {
            XCTFail("Expected failure")
        }
    }
}
