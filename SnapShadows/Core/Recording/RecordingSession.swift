import AVFoundation
@preconcurrency import ScreenCaptureKit

@MainActor
protocol RecordingSession: AnyObject {
    var status: RecordingStatus { get }
    func record(target: ResolvedTarget, options: RecordingOptions, file: StagedFile,
                started: @escaping @MainActor () -> Void,
                finalizing: @escaping @MainActor (String?) -> Void) async throws -> MovieInfo
    func stop()
}

/// ScreenCaptureKit reports stream startup, output startup and finalization separately.
/// Preserve a stop requested before the asynchronous stream startup completes.
struct RecordingGate {
    private(set) var streamStarted = false
    private(set) var outputStarted = false
    private(set) var stopRequested = false
    private(set) var stopIssued = false
    private(set) var completed = false

    mutating func streamReady() -> Bool {
        guard !completed else { return false }
        streamStarted = true
        return claimStop()
    }

    mutating func outputReady() -> Bool {
        guard !completed, !outputStarted else { return false }
        outputStarted = true
        return !stopRequested
    }

    mutating func requestStop() -> Bool {
        guard !completed else { return false }
        stopRequested = true
        return claimStop()
    }

    private mutating func claimStop() -> Bool {
        guard streamStarted, stopRequested, !stopIssued else { return false }
        stopIssued = true
        return true
    }

    mutating func finish() -> Bool {
        guard !completed else { return false }
        completed = true
        return true
    }
}

/// Created once per recording. ScreenCaptureKit owns the bounded media pipeline.
/// Delegate calls reach a single main-actor session and never block a capture queue.
@MainActor
final class DirectRecorder: NSObject, RecordingSession, SCStreamDelegate, SCRecordingOutputDelegate {
    private var stream: SCStream?
    private var output: SCRecordingOutput?
    private var gate = RecordingGate()
    private var continuation: CheckedContinuation<Void, Error>?
    private var timeout: Task<Void, Never>?
    private var onStarted: (@MainActor () -> Void)?
    private var onFinalizing: (@MainActor (String?) -> Void)?
    private var stopError: Error?

    var status: RecordingStatus {
        guard let output else { return .init() }
        let elapsed = output.recordedDuration.seconds
        return RecordingStatus(elapsed: elapsed.isFinite ? max(0, elapsed) : 0,
                               bytes: max(0, Int64(output.recordedFileSize)))
    }

    func record(target: ResolvedTarget, options: RecordingOptions, file: StagedFile,
                started: @escaping @MainActor () -> Void,
                finalizing: @escaping @MainActor (String?) -> Void) async throws -> MovieInfo {
        guard stream == nil, !gate.completed else { throw CaptureIssue.invalidMovie }
        let recordingConfig = SCRecordingOutputConfiguration()
        guard recordingConfig.availableOutputFileTypes.contains(.mov) else { throw CaptureIssue.unsupportedOutput }
        recordingConfig.outputURL = file.url
        recordingConfig.outputFileType = .mov
        guard recordingConfig.availableVideoCodecTypes.contains(.h264) else { throw CaptureIssue.unsupportedOutput }
        recordingConfig.videoCodecType = .h264
        let config = try target.configuration(video: options)
        let expected = PixelSize(width: config.width, height: config.height)
        let stream = SCStream(filter: target.filter, configuration: config, delegate: self)
        let output = SCRecordingOutput(configuration: recordingConfig, delegate: self)
        try stream.addRecordingOutput(output)
        self.stream = stream
        self.output = output
        onStarted = started
        onFinalizing = finalizing
        defer {
            timeout?.cancel()
            onStarted = nil
            onFinalizing = nil
            self.stream = nil
            self.output = nil
        }

        do {
            try await withCheckedThrowingContinuation { (wait: CheckedContinuation<Void, Error>) in
                continuation = wait
                armTimeout(seconds: 20)
                stream.startCapture { [weak self] error in
                    Task { @MainActor in self?.streamBegan(error) }
                }
            }
            return try await MovieInspector.inspect(file.url, expected: expected, expectsAudio: options.expectsAudio)
        } catch {
            throw file.preserving(CaptureIssue.explaining(error))
        }
    }

    /// Finalization rewrites the movie index, which grows with the recording. Allow 30 s plus
    /// 10 s per GiB written, capped at 5 minutes, so a long session is not cut off while finishing.
    nonisolated static func finalizeTimeout(bytes: Int64) -> Int {
        let gib = Double(max(0, bytes)) / Double(1 << 30)
        return min(300, 30 + Int((gib * 10).rounded(.up)))
    }

    func stop() {
        guard !gate.completed, !gate.stopRequested else { return }
        let shouldStopNow = gate.requestStop()
        onFinalizing?(nil)
        armTimeout(seconds: Self.finalizeTimeout(bytes: status.bytes))
        if shouldStopNow { stopStream() }
    }

    private func streamBegan(_ error: Error?) {
        guard !gate.completed else { return }
        if let error {
            complete(.failure(error))
        } else if gate.streamReady() {
            stopStream()
        }
    }

    private func stopStream() {
        stream?.stopCapture { [weak self] error in
            Task { @MainActor in
                guard let self, let error, !self.gate.completed else { return }
                // A stop error can race the output's final callback. Give it time to flush.
                self.stopError = error
                self.onFinalizing?(CaptureIssue.explaining(error).localizedDescription)
            }
        }
    }

    private func beganWriting() {
        guard gate.outputReady() else { return }
        timeout?.cancel()
        onStarted?()
    }

    private func interrupted(_ error: Error) {
        guard !gate.completed else { return }
        stopError = error
        onFinalizing?(CaptureIssue.explaining(error).localizedDescription)
        if !gate.stopRequested { stop() }
    }

    private func armTimeout(seconds: Int) {
        timeout?.cancel()
        timeout = Task { @MainActor [weak self] in
            // Measure awake time only. A continuous clock keeps running during system sleep,
            // so a stop requested at sleep would time out on wake and race real finalization.
            do { try await Task.sleep(for: .seconds(seconds), tolerance: nil, clock: .suspending) } catch { return }
            guard let self else { return }
            self.complete(.failure(self.stopError ?? CaptureIssue.timeout))
        }
    }

    private func complete(_ result: Result<Void, Error>) {
        guard gate.finish() else { return }
        timeout?.cancel()
        if !gate.stopIssued {
            // The encoder can fail or be stopped by macOS independently of the stream.
            stream?.stopCapture(completionHandler: nil)
        }
        onFinalizing?(nil)
        let waiter = continuation
        continuation = nil
        waiter?.resume(with: result)
    }

    nonisolated func recordingOutputDidStartRecording(_ recordingOutput: SCRecordingOutput) {
        Task { @MainActor [weak self] in self?.beganWriting() }
    }

    nonisolated func recordingOutputDidFinishRecording(_ recordingOutput: SCRecordingOutput) {
        Task { @MainActor [weak self] in self?.complete(.success(())) }
    }

    nonisolated func recordingOutput(_ recordingOutput: SCRecordingOutput, didFailWithError error: Error) {
        Task { @MainActor [weak self] in self?.complete(.failure(error)) }
    }

    nonisolated func stream(_ stream: SCStream, didStopWithError error: Error) {
        Task { @MainActor [weak self] in self?.interrupted(error) }
    }
}
