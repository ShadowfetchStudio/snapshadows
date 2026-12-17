@preconcurrency import AVFoundation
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
    private(set) var reconnected = false
    private(set) var endedEarly = false

    mutating func claimReconnect(_ error: Error) -> Bool {
        let failure = error as NSError
        guard streamStarted, outputStarted, !completed, !stopRequested, !reconnected,
              failure.domain == SCStreamErrorDomain,
              failure.code == SCStreamError.Code.failedApplicationConnectionInterrupted.rawValue else { return false }
        reconnected = true
        return true
    }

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

    /// The system writer finished its file. Without a Stop request, macOS ended the
    /// recording (for example while purging startup-disk space). Returns true then.
    mutating func outputFinished() -> Bool {
        guard !completed else { return false }
        if !stopRequested { endedEarly = true }
        return endedEarly
    }

    mutating func finish() -> Bool {
        guard !completed else { return false }
        completed = true
        return true
    }
}

enum CaptureSilence {
    case wait, refresh, finish

    static func action(age: Double, refreshed: Bool) -> Self {
        guard age.isFinite else { return .wait }
        if age >= 6 { return .finish }
        return age >= 2 && !refreshed ? .refresh : .wait
    }
}

/// One session per recording. Audio uses the system writer and silent video uses SilentMovieSink.
/// Delegate calls reach a single main-actor session and never block a capture queue.
@MainActor
final class DirectRecorder: NSObject, RecordingSession, SCStreamDelegate, SCRecordingOutputDelegate {
    private var stream: SCStream?
    private var output: SCRecordingOutput?
    private var silent: SilentMovieSink?
    private var replacement: (() -> SCStream)?
    private var reconnecting = false
    private var watchdog: Task<Void, Never>?
    private var refresh: ((SCStream) -> Void)?
    private var gate = RecordingGate()
    private var continuation: CheckedContinuation<Void, Error>?
    private var timeout: Task<Void, Never>?
    private var onStarted: (@MainActor () -> Void)?
    private var onFinalizing: (@MainActor (String?) -> Void)?
    private var stopError: Error?
    private var earlyEnd: Task<Void, Never>?

    /// Shown when the system writer finished a recording nobody stopped. The movie is complete
    /// up to that point, so it is kept, but the person must know it is shorter than expected.
    nonisolated static func earlyEndNotice(_ reason: Error?) -> String {
        if let reason {
            let explained = CaptureIssue.explaining(reason)
            if explained is CaptureIssue { return explained.localizedDescription }
        }
        return "macOS ended the recording before you chose Stop. The part recorded until then is saved."
    }

    var status: RecordingStatus {
        if let silent { return silent.status }
        guard let output else { return .init() }
        let elapsed = output.recordedDuration.seconds
        return RecordingStatus(elapsed: elapsed.isFinite ? max(0, elapsed) : 0,
                               bytes: max(0, Int64(output.recordedFileSize)))
    }

    func record(target: ResolvedTarget, options: RecordingOptions, file: StagedFile,
                started: @escaping @MainActor () -> Void,
                finalizing: @escaping @MainActor (String?) -> Void) async throws -> MovieInfo {
        guard stream == nil, !gate.completed else { throw CaptureIssue.invalidMovie }
        let config = try target.configuration(video: options)
        // Silent capture at 60 fps asks for twice the rate and keeps an even grid at 60.
        // The system writer used with audio records whatever the stream delivers, so it keeps the rate limit.
        if !options.expectsAudio { config.minimumFrameInterval = SilentMovieSink.requestInterval(fps: options.frameRate.rawValue) }
        let expected = PixelSize(width: config.width, height: config.height)
        let stream = SCStream(filter: target.filter, configuration: config, delegate: self)
        if options.expectsAudio {
            let recordingConfig = SCRecordingOutputConfiguration()
            guard recordingConfig.availableOutputFileTypes.contains(.mov) else { throw CaptureIssue.unsupportedOutput }
            recordingConfig.outputURL = file.url
            recordingConfig.outputFileType = .mov
            guard recordingConfig.availableVideoCodecTypes.contains(.h264) else { throw CaptureIssue.unsupportedOutput }
            recordingConfig.videoCodecType = .h264
            let output = SCRecordingOutput(configuration: recordingConfig, delegate: self)
            try stream.addRecordingOutput(output)
            self.output = output
        } else {
            let sink = try SilentMovieSink(url: file.url, size: expected, fps: options.frameRate.rawValue,
                started: { [weak self] in self?.beganWriting() },
                failed: { [weak self] error in self?.interrupted(error) })
            try stream.addStreamOutput(sink, type: .screen, sampleHandlerQueue: sink.queue)
            silent = sink
            refresh = { active in
                // Reconfigure the existing stream only. Never reopen a stopped
                // source or ask the picker for a different selection.
                active.updateConfiguration(config) { _ in }
            }
            // Keep the original picker selection and geometry. Never broaden capture.
            replacement = { [weak self] in
                SCStream(filter: target.filter, configuration: config, delegate: self)
            }
        }
        self.stream = stream
        onStarted = started
        onFinalizing = finalizing
        defer {
            timeout?.cancel()
            earlyEnd?.cancel()
            onStarted = nil
            onFinalizing = nil
            self.stream = nil
            self.output = nil
            silent?.closePreservingMedia()
            silent = nil
            watchdog?.cancel()
            refresh = nil
            replacement = nil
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
        if reconnecting { return }
        armTimeout(seconds: Self.finalizeTimeout(bytes: status.bytes))
        if shouldStopNow && (silent == nil || gate.outputStarted) { stopStream() }
    }

    private func streamBegan(_ error: Error?) {
        guard !gate.completed else { return }
        if let error {
            complete(.failure(error))
        } else if gate.streamReady() && (silent == nil || gate.outputStarted) {
            stopStream()
        }
    }

    private func stopStream() {
        stream?.stopCapture { [weak self] error in
            Task { @MainActor in
                guard let self, !self.gate.completed else { return }
                if let silent = self.silent {
                    if let error, self.stopError == nil {
                        self.onFinalizing?(CaptureIssue.explaining(error).localizedDescription)
                    }
                    silent.finish { [weak self] result in self?.complete(result) }
                    return
                }
                guard let error else { return }
                // A stop error can race the output's final callback. Give it time to flush.
                self.stopError = error
                self.onFinalizing?(CaptureIssue.explaining(error).localizedDescription)
            }
        }
    }

    private func beganWriting() {
        guard !gate.completed, !gate.outputStarted else { return }
        guard gate.outputReady() else {
            if silent != nil && gate.stopIssued { stopStream() }
            return
        }
        timeout?.cancel()
        if silent != nil {
            watchdog = Task { @MainActor [weak self] in
                var refreshed: CMTime?
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .milliseconds(500), clock: .suspending) } catch { return }
                    guard let self, !self.gate.completed, !self.gate.stopRequested,
                          let active = self.stream, let sink = self.silent else { return }
                    guard !self.reconnecting, let last = sink.heartbeat(for: active) else { continue }
                    let age = (CMClockGetTime(CMClockGetHostTimeClock()) - last).seconds
                    switch CaptureSilence.action(age: age, refreshed: refreshed == last) {
                    case .wait: continue
                    case .finish:
                        sink.disconnected(ObjectIdentifier(active), at: last)
                        self.onFinalizing?("Capture stopped sending frames. Check the saved portion and start a new recording.")
                        self.stop()
                        return
                    case .refresh:
                        refreshed = last
                        self.refresh?(active)
                    }
                }
            }
        }
        onStarted?()
    }

    private func interrupted(_ error: Error) {
        guard !gate.completed else { return }
        if silent != nil && !gate.outputStarted {
            stream?.stopCapture(completionHandler: nil)
            complete(.failure(error))
            return
        }
        stopError = error
        onFinalizing?(CaptureIssue.explaining(error).localizedDescription)
        // After an early end the file is already finished. Stopping again would only race it.
        if !gate.stopRequested && !gate.endedEarly { stop() }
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
        earlyEnd?.cancel()
        if gate.endedEarly {
            onFinalizing?(Self.earlyEndNotice(stopError))
        } else if gate.reconnected {
            onFinalizing?("The capture connection was interrupted. Check the recording for a gap.")
        } else if silent?.possibleGap == true {
            onFinalizing?("Frames paused between bursts of activity. Check the saved recording for a gap.")
        } else {
            onFinalizing?(nil)
        }
        let waiter = continuation
        continuation = nil
        waiter?.resume(with: result)
    }

    nonisolated func recordingOutputDidStartRecording(_ recordingOutput: SCRecordingOutput) {
        Task { @MainActor [weak self] in self?.beganWriting() }
    }

    nonisolated func recordingOutputDidFinishRecording(_ recordingOutput: SCRecordingOutput) {
        Task { @MainActor [weak self] in self?.outputFinished() }
    }

    private func outputFinished() {
        guard gate.outputFinished() else {
            complete(.success(()))
            return
        }
        // The stream's own stop error, which names the reason, can follow the writer's
        // finish callback. Give it a moment, then keep the finished file with a warning.
        onFinalizing?(nil)
        earlyEnd = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .milliseconds(750), clock: .suspending) } catch { return }
            self?.complete(.success(()))
        }
    }

    nonisolated func recordingOutput(_ recordingOutput: SCRecordingOutput, didFailWithError error: Error) {
        Task { @MainActor [weak self] in self?.complete(.failure(error)) }
    }

    private func streamEnded(_ id: ObjectIdentifier, error: Error) {
        guard !gate.completed, let active = stream, ObjectIdentifier(active) == id else { return }
        guard let silent, let replacement, gate.claimReconnect(error) else {
            if reconnecting { finishDisconnected(error) } else { interrupted(error) }
            return
        }
        silent.disconnected(id)
        self.replacement = nil
        reconnecting = true
        let next = replacement()
        stream = next
        do {
            try next.addStreamOutput(silent, type: .screen, sampleHandlerQueue: silent.queue)
        } catch {
            finishDisconnected(error)
            return
        }
        // A failed restart must still flush the previous frames.
        timeout?.cancel()
        timeout = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .seconds(8), clock: .suspending) } catch { return }
            self?.finishDisconnected(CaptureIssue.timeout)
        }
        next.startCapture { [weak self] failure in
            Task { @MainActor in
                guard let self, self.reconnecting, !self.gate.completed else { return }
                if let failure { self.finishDisconnected(failure); return }
                self.reconnecting = false
                self.timeout?.cancel()
                if self.gate.stopRequested {
                    self.armTimeout(seconds: Self.finalizeTimeout(bytes: self.status.bytes))
                    self.stopStream()
                } else {
                    // A successful restart callback does not guarantee a usable frame.
                    // Bound a stalled replacement without discarding the earlier take.
                    self.timeout = Task { @MainActor [weak self] in
                        do { try await Task.sleep(for: .seconds(8), clock: .suspending) } catch { return }
                        guard let self, !self.gate.completed, !self.gate.stopRequested,
                              let active = self.stream, self.silent?.receivedFrame(from: active) == false else { return }
                        self.interrupted(CaptureIssue.timeout)
                    }
                }
            }
        }
    }

    private func finishDisconnected(_ error: Error) {
        guard reconnecting, !gate.completed, let silent else { return }
        reconnecting = false
        _ = gate.requestStop()
        onFinalizing?(CaptureIssue.explaining(error).localizedDescription)
        stream?.stopCapture(completionHandler: nil)
        armTimeout(seconds: Self.finalizeTimeout(bytes: status.bytes))
        silent.finish { [weak self] result in self?.complete(result) }
    }

    nonisolated func stream(_ stream: SCStream, didStopWithError error: Error) {
        let id = ObjectIdentifier(stream)
        Task { @MainActor [weak self] in self?.streamEnded(id, error: error) }
    }
}

/// Frames can only arrive on display refreshes. A 100 Hz display offers 10 ms steps, so asking
/// ScreenCaptureKit for at least 16.7 ms between frames yields mostly 20 ms steps, about 55 fps.
/// At 60 fps the silent recorder asks for frames twice as often and keeps them on a fixed grid,
/// which averages the exact rate on any refresh rate at or above it.
struct FramePacer {
    let interval: Double
    private var next: Double?

    init(fps: Int) { interval = 1 / Double(fps) }

    mutating func admit(_ seconds: Double) -> Bool {
        guard seconds.isFinite else { return false }
        guard let next else { self.next = seconds + interval; return true }
        // A refresh slightly before its slot counts for it. Display timing jitters by a millisecond or two.
        guard seconds >= next - interval / 4 else { return false }
        // After a pause, restart the grid from this frame instead of rushing to catch up.
        self.next = seconds - next >= interval ? seconds + interval : next + interval
        return true
    }
}

/// Sparse frames are normal on a static screen. Flag a possible pause only
/// when sustained activity brackets it, using timestamps the writer accepted.
/// ScreenCaptureKit keeps sending idle callbacks while content is unchanged,
/// so a pause counts only if the service itself also went silent.
struct FrameCadence {
    private var previous: Double?
    private var heard: Double?
    private var silence = 0.0
    private var streak = 0
    private var pending = false
    private(set) var possibleGap = false

    /// The service reported unchanged content. No frame is written for it.
    mutating func idle(_ seconds: Double) {
        guard seconds.isFinite, let previous, seconds > previous else { return }
        hear(seconds)
    }

    private mutating func hear(_ seconds: Double) {
        guard let heard else { self.heard = seconds; return }
        guard seconds > heard else { return }
        silence = max(silence, seconds - heard)
        self.heard = seconds
    }

    mutating func accept(_ seconds: Double) {
        guard seconds.isFinite else { return }
        guard let previous else { self.previous = seconds; heard = seconds; return }
        let delta = seconds - previous
        guard delta > 0 else { return }
        self.previous = seconds
        hear(seconds)
        defer { silence = 0 }
        if delta > 0.1 {
            pending = streak >= 5 && silence >= 0.5
            streak = 0
        } else {
            streak = min(5, streak + 1)
            if pending && streak == 5 { possibleGap = true }
        }
    }
}

/// Silent capture writes directly to the staged MOV. The sample queue owns the writer,
/// its input and timestamps. Only a small progress snapshot crosses to the main actor.
final class SilentMovieSink: NSObject, SCStreamOutput, @unchecked Sendable {
    let queue = DispatchQueue(label: "SnapShadows.silent-movie", qos: .userInitiated)
    private let writer: AVAssetWriter
    private let input: AVAssetWriterInput
    private let url: URL
    private let frame: CMTime
    private let started: @MainActor @Sendable () -> Void
    private let failed: @MainActor @Sendable (Error) -> Void
    private var first: CMTime?
    private var last: CMTime?
    private var latestImage: CMSampleBuffer?
    private var closing = false
    private var finishing = false
    private let lock = NSLock()
    private var progress = RecordingStatus()
    private var disconnectedSource: ObjectIdentifier?
    private var disconnectedAt: CMTime?
    private var cadence = FrameCadence()
    private var pacer: FramePacer
    /// At 60 fps, half the frame interval: enough refreshes for the pacer to fill an even grid on a
    /// 100 Hz display, without asking for every refresh of a faster one. Measured on a 100 Hz display,
    /// the same request at 30 fps reached 30.00 fps but lengthened the longest interval from 40 to
    /// 53 ms, so 30 fps keeps its own interval.
    static func requestInterval(fps: Int) -> CMTime {
        CMTime(value: 1, timescale: CMTimeScale(fps >= 60 ? fps * 2 : fps))
    }
    private var lastActivity: CMTime?
    private var source: ObjectIdentifier?
    /// The source window is hidden or minimized. ScreenCaptureKit then sends one suspended
    /// status and nothing more until it returns, so the silence must not count as a stall.
    private var suspended = false
    func heartbeat(for stream: SCStream) -> CMTime? {
        lock.withLock { source == ObjectIdentifier(stream) && !suspended ? lastActivity : nil }
    }
    var possibleGap: Bool { lock.withLock { cadence.possibleGap } }
    func receivedFrame(from stream: SCStream) -> Bool {
        lock.withLock { source == ObjectIdentifier(stream) }
    }
    private var clockStart: TimeInterval?
    var status: RecordingStatus {
        lock.withLock {
            guard let clockStart else { return progress }
            return RecordingStatus(elapsed: max(progress.elapsed, ProcessInfo.processInfo.systemUptime - clockStart),
                                   bytes: progress.bytes)
        }
    }

    init(url: URL, size: PixelSize, fps: Int, started: @escaping @MainActor @Sendable () -> Void,
         failed: @escaping @MainActor @Sendable (Error) -> Void) throws {
        self.url = url
        self.started = started
        self.failed = failed
        frame = CMTime(value: 1, timescale: CMTimeScale(fps))
        pacer = FramePacer(fps: fps)
        writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        writer.movieFragmentInterval = CMTime(seconds: 5, preferredTimescale: 600)
        input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: size.width, AVVideoHeightKey: size.height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAllowFrameReorderingKey: false,
                AVVideoExpectedSourceFrameRateKey: fps,
                AVVideoMaxKeyFrameIntervalKey: fps * 2
            ]
        ])
        input.expectsMediaDataInRealTime = true
        super.init()
        guard writer.canAdd(input) else { throw CaptureIssue.unsupportedOutput }
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? CaptureIssue.movieNotWritten }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sample: CMSampleBuffer, of type: SCStreamOutputType) {
        guard !closing, type == .screen, sample.isValid,
              let attachments = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: false)
                as? [[SCStreamFrameInfo: Any]],
              let raw = attachments.first?[.status] as? Int else { return }
        switch SCFrameStatus(rawValue: raw) {
        case .complete where sample.imageBuffer != nil:
            appendFrame(sample, from: ObjectIdentifier(stream))
        case .idle:
            noteIdle(sample.presentationTimeStamp, from: ObjectIdentifier(stream))
        case .suspended:
            noteSuspended(from: ObjectIdentifier(stream))
        default:
            return
        }
    }

    // Called only on the stream output queue. Idle callbacks carry no image.
    // They show the service is running while the content stays unchanged.
    private func noteIdle(_ pts: CMTime, from streamID: ObjectIdentifier) {
        dispatchPrecondition(condition: .onQueue(queue))
        guard !closing, disconnectedSource != streamID, pts.isNumeric, let first else { return }
        let elapsed = (pts - first).seconds
        lock.withLock {
            if source == streamID {
                lastActivity = CMClockGetTime(CMClockGetHostTimeClock())
                suspended = false
            }
            cadence.idle(elapsed)
        }
    }

    // Called only on the stream output queue.
    private func noteSuspended(from streamID: ObjectIdentifier) {
        dispatchPrecondition(condition: .onQueue(queue))
        guard !closing, disconnectedSource != streamID else { return }
        lock.withLock { if source == streamID { suspended = true } }
    }

    // Called only on the stream output queue.
    func appendFrame(_ sample: CMSampleBuffer, from streamID: ObjectIdentifier? = nil) {
        dispatchPrecondition(condition: .onQueue(queue))
        guard !closing, disconnectedSource == nil || disconnectedSource != streamID else { return }
        let pts = sample.presentationTimeStamp
        guard pts.isNumeric, last.map({ pts > $0 }) ?? true else { return }
        guard writer.status == .writing else { fail(); return }
        guard pacer.admit(pts.seconds) else { return }
        guard input.isReadyForMoreMediaData else { return }
        if first == nil { writer.startSession(atSourceTime: pts) }
        guard input.append(sample) else { fail(); return }
        disconnectedAt = nil
        last = pts
        latestImage = sample
        if first == nil {
            first = pts
            lock.withLock { clockStart = ProcessInfo.processInfo.systemUptime }
            Task { @MainActor [started] in started() }
        }
        guard let first else { return }
        let elapsed = (pts - first).seconds
        let reported = lock.withLock {
            source = streamID
            lastActivity = CMClockGetTime(CMClockGetHostTimeClock())
            suspended = false
            cadence.accept(elapsed)
            return progress.elapsed
        }
        if elapsed - reported >= 0.5 {
            var current = url
            current.removeAllCachedResourceValues()
            let bytes = (try? current.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            lock.withLock { progress = RecordingStatus(elapsed: elapsed, bytes: Int64(bytes)) }
        }
    }

    private func fail() {
        closing = true
        let error = writer.error ?? CaptureIssue.movieNotWritten
        Task { @MainActor [failed] in failed(error) }
    }

    // A still screen is valid footage. Time spent waiting for a failed
    // replacement stream is not. Only a newly written frame clears the cutoff.
    func disconnected(_ id: ObjectIdentifier, at time: CMTime = CMClockGetTime(CMClockGetHostTimeClock())) {
        queue.async { [self] in
            disconnectedSource = id
            disconnectedAt = time
        }
    }

    func finish(_ done: @escaping @MainActor @Sendable (Result<Void, Error>) -> Void) {
        let requested = CMClockGetTime(CMClockGetHostTimeClock())
        queue.async { [self] in
            let stopTime = disconnectedAt ?? requested
            closing = true
            guard !finishing, let last, writer.status == .writing else {
                let error = writer.error ?? CaptureIssue.movieNotWritten
                Task { @MainActor in done(.failure(error)) }
                return
            }
            // A static window may emit no new samples for minutes. Some readers
            // ignore a trailing empty edit, so put real video at the end.
            if (stopTime - last).seconds > 0.25, let latestImage {
                var timing = CMSampleTimingInfo(duration: frame, presentationTimeStamp: stopTime - frame,
                                                decodeTimeStamp: .invalid)
                var tail: CMSampleBuffer?
                guard input.isReadyForMoreMediaData,
                      CMSampleBufferCreateCopyWithNewTiming(allocator: kCFAllocatorDefault,
                          sampleBuffer: latestImage, sampleTimingEntryCount: 1,
                          sampleTimingArray: &timing, sampleBufferOut: &tail) == noErr,
                      let tail, input.append(tail) else {
                    let error = writer.error ?? CaptureIssue.movieNotWritten
                    Task { @MainActor in done(.failure(error)) }
                    return
                }
            }
            self.latestImage = nil
            finishing = true
            writer.endSession(atSourceTime: CMTimeMaximum(last + frame, stopTime))
            input.markAsFinished()
            writer.finishWriting { [self] in
                let result: Result<Void, Error> = writer.status == .completed
                    ? .success(()) : .failure(writer.error ?? CaptureIssue.movieNotWritten)
                Task { @MainActor in done(result) }
            }
        }
    }

    /// Cancellation removes the writer's file. Once a frame exists, leave a
    /// recoverable staged movie even if the normal stop callback timed out.
    func closePreservingMedia() {
        queue.async { [self] in
            closing = true
            latestImage = nil
            guard !finishing, writer.status == .writing else { return }
            guard let last else {
                writer.cancelWriting()
                return
            }
            finishing = true
            writer.endSession(atSourceTime: last + frame)
            input.markAsFinished()
            writer.finishWriting { [self] in
                // Retain the writer through asynchronous finalization.
                withExtendedLifetime(self) {}
            }
        }
    }
}
