import Foundation

enum CapturePhase: Equatable, Sendable {
    case idle
    case preparing
    case selecting
    case countdown(Int)
    case saving
    case starting
    case recording
    case finalizing

    var isCancellable: Bool {
        switch self {
        case .preparing, .selecting, .countdown: true
        default: false
        }
    }

    var label: String {
        switch self {
        case .idle: "Ready"
        case .preparing: "Preparing…"
        case .selecting: "Choosing a target…"
        case .countdown(let value): "Starting in \(value)…"
        case .saving: "Saving screenshot…"
        case .starting: "Starting recording…"
        case .recording: "Recording"
        case .finalizing: "Finishing recording…"
        }
    }
}

/// The session token prevents late callbacks from an old stream altering a later capture.
struct CaptureLifecycle: Equatable, Sendable {
    private(set) var phase: CapturePhase = .idle
    private(set) var token: UUID?
    private(set) var mode: CaptureMode?

    mutating func begin(_ mode: CaptureMode) -> UUID? {
        guard phase == .idle else { return nil }
        let id = UUID()
        self.mode = mode
        token = id
        phase = .preparing
        return id
    }

    @discardableResult
    mutating func transition(_ next: CapturePhase, for id: UUID) -> Bool {
        guard token == id else { return false }
        switch (phase, next) {
        case (.preparing, .selecting): break
        case (.selecting, .countdown(let n)) where n > 0: break
        case (.countdown(let old), .countdown(let n)) where old == n + 1 && n > 0: break
        case (.selecting, .saving), (.countdown(1), .saving):
            guard mode == .screenshot else { return false }
        case (.selecting, .starting), (.countdown(1), .starting):
            guard mode == .recording else { return false }
        case (.starting, .recording), (.recording, .finalizing), (.starting, .finalizing): break
        default: return false
        }
        phase = next
        return true
    }

    @discardableResult
    mutating func finish(_ id: UUID) -> Bool {
        guard id == token else { return false }
        phase = .idle
        token = nil
        mode = nil
        return true
    }
}
