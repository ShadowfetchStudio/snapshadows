import AppKit
import Observation

@MainActor
protocol PowerActivity: AnyObject {
    func begin()
    func end()
}

/// Prevents idle display and system sleep while a recording is actively capturing.
/// Explicit manual sleep (e.g. lid close) still delivers `willSleepNotification` and saves cleanly.
@MainActor
final class ProcessInfoActivity: PowerActivity {
    private var token: (any NSObjectProtocol)?

    func begin() {
        guard token == nil else { return }
        token = ProcessInfo.processInfo.beginActivity(
            options: [.idleDisplaySleepDisabled, .idleSystemSleepDisabled, .userInitiated],
            reason: "Recording screen with SnapShadows"
        )
    }

    func end() {
        guard let token else { return }
        self.token = nil
        ProcessInfo.processInfo.endActivity(token)
    }
}

@MainActor @Observable
final class CaptureCoordinator {
    typealias Completion = (Result<CapturedMedia, Error>?, CaptureRequest, String?) -> Void

    private(set) var lifecycle = CaptureLifecycle()
    private(set) var request: CaptureRequest?
    private(set) var progress = RecordingStatus()
    private(set) var latest: CapturedMedia?
    private(set) var outputPixels: PixelSize?
    private(set) var interruption: String?
    var phase: CapturePhase { lifecycle.phase }
    var isIdle: Bool { phase == .idle }
    var canStop: Bool { phase == .recording || phase == .starting }

    @ObservationIgnored var changed: (() -> Void)?
    @ObservationIgnored var completed: Completion?
    @ObservationIgnored var willCapture: (() -> Void)?
    @ObservationIgnored private let permissions: any PermissionChecking
    @ObservationIgnored private let selector: any TargetSelecting
    @ObservationIgnored private let screenshot: any ScreenshotCapturing
    @ObservationIgnored private let store: any MediaStoring
    @ObservationIgnored private let makeSession: @MainActor () -> any RecordingSession
    @ObservationIgnored private let activity: any PowerActivity
    @ObservationIgnored private var captureTask: Task<Void, Never>?
    @ObservationIgnored private var watchTask: Task<Void, Never>?
    @ObservationIgnored private var recorder: (any RecordingSession)?
    @ObservationIgnored private var displayID: CGDirectDisplayID?
    @ObservationIgnored private var windowID: CGWindowID?

    init(permissions: any PermissionChecking, selector: any TargetSelecting,
         screenshot: any ScreenshotCapturing = ScreenshotEngine(), store: any MediaStoring = MediaStore(),
         makeSession: @escaping @MainActor () -> any RecordingSession = { DirectRecorder() },
         activity: any PowerActivity = ProcessInfoActivity()) {
        self.permissions = permissions
        self.selector = selector
        self.screenshot = screenshot
        self.store = store
        self.makeSession = makeSession
        self.activity = activity
    }

    @discardableResult
    func start(_ request: CaptureRequest) -> Bool {
        guard let id = lifecycle.begin(request.mode) else { return false }
        self.request = request
        progress = .init()
        interruption = nil
        outputPixels = nil
        captureTask = Task { [weak self] in
            guard let self else { return }
            do {
                let saved = try await self.run(request, id: id)
                self.finish(id, request: request, result: .success(saved))
            } catch is CancellationError {
                self.finish(id, request: request, result: nil)
            } catch {
                self.finish(id, request: request, result: Task.isCancelled ? nil : .failure(CaptureIssue.explaining(error)))
            }
        }
        changed?()
        return true
    }

    private func run(_ request: CaptureRequest, id: UUID) async throws -> CapturedMedia {
        try Task.checkCancellation()
        try await permissions.authorize(request)
        try Task.checkCancellation()
        try await store.validate(request.destination, recording: request.mode == .recording)
        try Task.checkCancellation()
        guard transition(.selecting, id) else { throw CancellationError() }
        let target = try await selector.select(request)
        try Task.checkCancellation()
        displayID = target.displayID
        windowID = target.windowID
        outputPixels = request.mode == .screenshot ? target.pixels : try target.pixels.fitted(to: request.video.preset)
        for seconds in stride(from: request.delay.rawValue, through: 1, by: -1) {
            guard transition(.countdown(seconds), id) else { throw CancellationError() }
            try await Task.sleep(for: .seconds(1))
        }

        willCapture?()
        // Give dismissed picker panels one compositor cycle to disappear. Display filters
        // additionally exclude this process, even if the user reopens the status popover.
        try await Task.sleep(for: .milliseconds(160))
        try Task.checkCancellation()
        if request.mode == .screenshot {
            guard transition(.saving, id) else { throw CancellationError() }
            let image = try await screenshot.capture(target)
            return try await store.saveImage(image, in: request.destination, format: request.format,
                                             naming: request.naming, target: request.target)
        }

        try await store.validate(request.folder, recording: true)
        try Task.checkCancellation()
        let file = StagedFile(folder: request.folder, mode: .recording, naming: request.naming, target: request.target)
        let session = makeSession()
        recorder = session
        guard transition(.starting, id) else { throw CancellationError() }
        let movie = try await session.record(target: target, options: request.video, file: file) {
            [weak self] in
            guard let self, self.transition(.recording, id) else { return }
            self.watch(id, folder: request.folder)
        } finalizing: { [weak self] notice in
            guard let self, self.lifecycle.token == id else { return }
            if let notice, self.interruption == nil { self.interruption = notice }
            self.beginFinalizing(id)
        }
        beginFinalizing(id)
        return try await store.finish(file, movie: movie)
    }

    @discardableResult
    private func transition(_ phase: CapturePhase, _ id: UUID) -> Bool {
        guard lifecycle.transition(phase, for: id) else { return false }
        if phase == .recording { activity.begin() }
        changed?()
        return true
    }

    /// Keeps "Last capture" accurate after the user saves a clipboard-only screenshot or
    /// moves the file to the Trash.
    func updateLatest(_ old: URL, to media: CapturedMedia?) {
        guard latest?.url == old else { return }
        latest = media
    }

    func cancel() {
        guard phase.isCancellable else { return }
        captureTask?.cancel()
        selector.cancel()
    }

    func stop(reason: String? = nil) {
        guard canStop, let id = lifecycle.token, let recorder else { return }
        if let reason { interruption = reason }
        beginFinalizing(id)
        recorder.stop()
    }

    func interrupt(_ reason: String) {
        if phase.isCancellable { cancel() } else { stop(reason: reason) }
    }

    func screensChanged() {
        guard let displayID else { return }
        if !NSScreen.screens.contains(where: { $0.displayID == displayID }) {
            interrupt("The selected display disconnected.")
        }
    }

    private func beginFinalizing(_ id: UUID) {
        guard lifecycle.token == id else { return }
        activity.end()
        watchTask?.cancel()
        if let recorder { progress = recorder.status }
        _ = transition(.finalizing, id)
    }

    /// A hidden app or minimized window leaves the on-screen list but still exists, and
    /// recording resumes when it returns. Only a window missing from the full list has closed.
    /// Nil when the window server gives no answer.
    nonisolated static func windowExists(_ id: CGWindowID) -> Bool? {
        guard let windows = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] else { return nil }
        return windows.contains { ($0[kCGWindowNumber as String] as? NSNumber)?.uint32Value == id }
    }

    private func watch(_ id: UUID, folder: URL) {
        watchTask?.cancel()
        watchTask = Task { [weak self] in
            var ticks = 0
            var monitor = AudioProgressMonitor()
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(500)) } catch { return }
                guard let self, self.lifecycle.token == id, self.phase == .recording,
                      let recorder = self.recorder else { return }
                var sample = recorder.status
                if self.request?.video.expectsAudio == true {
                    sample.isStalled = monitor.observe(sample, at: .now)
                }
                self.progress = sample
                self.changed?()
                ticks += 1
                if ticks.isMultiple(of: 4), let windowID = self.windowID, Self.windowExists(windowID) == false {
                    self.stop(reason: "The recorded window closed.")
                    return
                }
                if ticks.isMultiple(of: 6) {
                    do { try await self.store.checkRecordingSpace(folder) }
                    catch {
                        guard self.lifecycle.token == id else { return }
                        self.stop(reason: error.localizedDescription)
                        return
                    }
                }
            }
        }
    }

    private func finish(_ id: UUID, request: CaptureRequest, result: Result<CapturedMedia, Error>?) {
        guard lifecycle.token == id else { return }
        activity.end()
        watchTask?.cancel()
        watchTask = nil
        captureTask = nil
        recorder = nil
        selector.cleanUp()
        displayID = nil
        windowID = nil
        if case .success(let media) = result { latest = media }
        self.request = nil
        lifecycle.finish(id)
        changed?()
        completed?(result, request, interruption)
    }
}
