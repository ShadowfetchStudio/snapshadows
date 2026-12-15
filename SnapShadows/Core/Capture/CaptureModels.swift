import Foundation

enum CaptureMode: String, CaseIterable, Codable, Sendable {
    case screenshot, recording

    var name: String { self == .screenshot ? "Screenshot" : "Record" }
    var verb: String { self == .screenshot ? "Capture" : "Record" }
    var symbol: String { self == .screenshot ? "camera" : "video" }
}

enum CaptureTarget: String, CaseIterable, Codable, Sendable {
    case region, window, display

    var name: String {
        switch self {
        case .region: "Region"
        case .window: "Window"
        case .display: "Display"
        }
    }

    var symbol: String {
        switch self {
        case .region: "viewfinder"
        case .window: "macwindow"
        case .display: "display"
        }
    }

    var hint: String {
        switch self {
        case .region: "Drag to select an area"
        case .window: "Choose a window"
        case .display: "Select an entire screen"
        }
    }
}

enum VideoPreset: Int, CaseIterable, Codable, Sendable {
    case fullHD = 1080, hd = 720, compact = 480

    var label: String { "\(rawValue)p" }
    var bounds: PixelSize {
        switch self {
        case .fullHD: PixelSize(width: 1920, height: 1080)
        case .hd: PixelSize(width: 1280, height: 720)
        case .compact: PixelSize(width: 854, height: 480)
        }
    }
}

enum CaptureDelay: Int, CaseIterable, Codable, Sendable {
    case none = 0, three = 3, five = 5, ten = 10
    var label: String { self == .none ? "Off" : "\(rawValue) seconds" }
}

struct RecordingOptions: Equatable, Codable, Sendable {
    var preset: VideoPreset = .fullHD
    var systemAudio = false
    var microphone = false
    var cursor = true

    var expectsAudio: Bool { systemAudio || microphone }
    var soundLabel: String {
        switch (systemAudio, microphone) {
        case (true, true): "System + mic"
        case (true, false): "System audio"
        case (false, true): "Microphone"
        case (false, false): "No audio"
        }
    }
}

struct CaptureRequest: Sendable, Equatable {
    let mode: CaptureMode
    let target: CaptureTarget
    let folder: URL
    let delay: CaptureDelay
    let video: RecordingOptions
    let copyPNG: Bool
    let preview: Bool
    var previousRegion: DisplayRegion?
}

struct CapturedMedia: Equatable, Identifiable, Sendable {
    let url: URL
    let pixels: PixelSize
    let byteCount: Int64
    let movie: MovieInfo?
    var id: URL { url }
    var isImage: Bool { movie == nil }
    var sizeText: String { ByteCountFormatter.string(fromByteCount: byteCount, countStyle: .file) }
}

struct MovieInfo: Equatable, Sendable {
    let pixels: PixelSize
    let duration: TimeInterval
    let audioTracks: Int
    let nominalFPS: Float
}

struct RecordingStatus: Equatable, Sendable {
    var elapsed: TimeInterval = 0
    var bytes: Int64 = 0

    static func timestamp(_ seconds: TimeInterval) -> String {
        let total = seconds.isFinite && seconds > 0 && seconds < 1e12 ? Int(seconds) : 0
        let mmss = String(format: "%02d:%02d", total / 60 % 60, total % 60)
        return total >= 3600 ? String(format: "%02d:", total / 3600) + mmss : mmss
    }

    var clock: String { Self.timestamp(elapsed) }
    var sizeText: String { ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file) }
}

enum CaptureIssue: LocalizedError, Equatable, Sendable {
    case screenPermission
    case microphonePermission
    case missingMicrophone
    case targetLost
    case invalidSize
    case notWritable
    case insufficientDisk
    case pngEncoding
    case unsupportedOutput
    case invalidMovie
    case missingAudio
    case unexpectedAudio
    case timeout
    case recording(String)
    case save(String, URL)

    var errorDescription: String? {
        switch self {
        case .screenPermission:
            "Allow SnapShadows in System Settings → Privacy & Security → Screen & System Audio Recording. Reopen the app if macOS asks you to."
        case .microphonePermission:
            "Allow microphone access in Privacy & Security, or turn off Microphone before recording."
        case .missingMicrophone: "Connect a microphone or turn off Microphone before recording."
        case .targetLost: "The display or window changed. Select it again."
        case .invalidSize: "Select a larger area. Recordings need at least 16 pixels on each side after scaling."
        case .notWritable: "The save folder is unavailable. Pick a writable folder in Settings."
        case .insufficientDisk: "There is too little disk space. Free up space or choose a different save folder."
        case .pngEncoding: "The image could not be saved as a complete PNG. Check the save folder and free space."
        case .unsupportedOutput: "H.264 recording in a QuickTime movie is unavailable on this Mac."
        case .invalidMovie: "The recording could not be verified. It may be incomplete."
        case .missingAudio: "No audio track was found in the recording. Check the audio inputs and try again."
        case .unexpectedAudio: "An unexpected audio track was found. Check the file before sharing."
        case .timeout: "The recorder did not finish in time. The file may be incomplete."
        case .recording(let detail): detail
        case .save(let detail, let location): "\(detail)\n\nCheck the unfinished file at \(location.path)."
        }
    }

    var recoveryURL: URL? {
        if case .save(_, let url) = self { return url }
        return nil
    }
}
