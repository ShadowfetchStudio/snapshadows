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
    /// The source's own pixel size, limited to the largest frame H.264 hardware encoders accept.
    case native = 0
    case fullHD = 1080, hd = 720, compact = 480

    var label: String { self == .native ? "Native" : "\(rawValue)p" }
    var bounds: PixelSize {
        switch self {
        case .native: PixelSize(width: 4096, height: 2304)
        case .fullHD: PixelSize(width: 1920, height: 1080)
        case .hd: PixelSize(width: 1280, height: 720)
        case .compact: PixelSize(width: 854, height: 480)
        }
    }
    var detail: String { self == .native ? "Up to \(bounds.description)" : bounds.description }
}

enum FrameRate: Int, CaseIterable, Codable, Sendable {
    case thirty = 30, sixty = 60
    var label: String { "\(rawValue) fps" }
}

/// What happens to a finished screenshot. Recordings are always saved to the folder.
enum AfterCapture: String, CaseIterable, Codable, Sendable {
    case save, saveAndCopy, copyOnly

    var label: String {
        switch self {
        case .save: "Save to folder"
        case .saveAndCopy: "Save and copy"
        case .copyOnly: "Copy to clipboard only"
        }
    }
    var shortLabel: String {
        switch self {
        case .save: "Save"
        case .saveAndCopy: "Save + Copy"
        case .copyOnly: "Clipboard"
        }
    }
    var symbol: String {
        switch self {
        case .save: "square.and.arrow.down"
        case .saveAndCopy: "square.and.arrow.down.on.square"
        case .copyOnly: "doc.on.clipboard"
        }
    }
    var copies: Bool { self != .save }
}

enum PreviewStyle: String, CaseIterable, Codable, Sendable {
    case floating, window, none

    var label: String {
        switch self {
        case .floating: "Floating thumbnail"
        case .window: "Preview window"
        case .none: "Don’t show"
        }
    }
}

enum ImageFormat: String, CaseIterable, Codable, Sendable {
    case png, jpeg, heic

    var name: String { rawValue.uppercased() }
    var fileExtension: String { self == .jpeg ? "jpg" : rawValue }
    var typeIdentifier: String {
        switch self {
        case .png: "public.png"
        case .jpeg: "public.jpeg"
        case .heic: "public.heic"
        }
    }
    var detail: String {
        switch self {
        case .png: "Lossless, largest files"
        case .jpeg: "Smaller files, widely compatible"
        case .heic: "Smallest files, best on Apple devices"
        }
    }
    static let readableExtensions: Set<String> = ["png", "jpg", "jpeg", "heic"]
}

/// Turns a pattern such as `{type} {date} at {time}` into a safe file name without an extension.
struct FileNaming: Equatable, Sendable {
    static let standardPattern = "{type} {date} at {time}"
    static let tokens: [(token: String, meaning: String)] = [
        ("{type}", "Screenshot or Recording"), ("{target}", "Region, Window or Display"),
        ("{date}", "2026-12-15"), ("{time}", "14.05.09")
    ]
    var pattern: String

    init(_ pattern: String = FileNaming.standardPattern) { self.pattern = pattern }

    func baseName(mode: CaptureMode, target: CaptureTarget?, date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let day = String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
        let time = String(format: "%02d.%02d.%02d", parts.hour ?? 0, parts.minute ?? 0, parts.second ?? 0)
        var name = pattern
            .replacingOccurrences(of: "{type}", with: mode == .screenshot ? "Screenshot" : "Recording")
            .replacingOccurrences(of: "{target}", with: target?.name ?? "Capture")
            .replacingOccurrences(of: "{date}", with: day)
            .replacingOccurrences(of: "{time}", with: time)
        // Finder shows ":" as "/" and "/" separates paths. Neither may appear in a name.
        // Replace separators even when a combining mark follows the slash. Leave room
        // for the extension and collision suffix without splitting a composed character.
        var cleaned = ""
        for scalar in name.unicodeScalars {
            if CharacterSet.controlCharacters.contains(scalar) && scalar.value != 0x200D { continue }
            if CharacterSet.newlines.contains(scalar) { continue }
            cleaned.unicodeScalars.append(scalar == "/" || scalar == ":" ? "-" : scalar)
        }
        name = ""
        var remaining = 200
        for character in cleaned.drop(while: { $0.isWhitespace || $0 == "." }) {
            let length = character.utf8.count
            guard length <= remaining else { break }
            name.append(character)
            remaining -= length
        }
        name = name.trimmingCharacters(in: .whitespaces)
        if name.isEmpty || name.hasPrefix(StagedFile.prefix) {
            return Self().baseName(mode: mode, target: target, date: date)
        }
        return name
    }
}

enum CaptureDelay: Int, CaseIterable, Codable, Sendable {
    case none = 0, three = 3, five = 5, ten = 10
    var label: String { self == .none ? "Off" : "\(rawValue) seconds" }
}

struct RecordingOptions: Equatable, Codable, Sendable {
    var preset: VideoPreset = .fullHD
    var frameRate: FrameRate = .thirty
    var systemAudio = false
    var microphone = false
    var cursor = true
    var showClicks = false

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

extension RecordingOptions {
    private enum CodingKeys: String, CodingKey {
        case preset, frameRate, systemAudio, microphone, cursor, showClicks
    }

    /// Settings saved by an older version lack newer keys. Fill them with defaults
    /// instead of failing, which would reset every preference.
    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        preset = (try? values.decodeIfPresent(VideoPreset.self, forKey: .preset)) ?? preset
        frameRate = (try? values.decodeIfPresent(FrameRate.self, forKey: .frameRate)) ?? frameRate
        systemAudio = (try? values.decodeIfPresent(Bool.self, forKey: .systemAudio)) ?? systemAudio
        microphone = (try? values.decodeIfPresent(Bool.self, forKey: .microphone)) ?? microphone
        cursor = (try? values.decodeIfPresent(Bool.self, forKey: .cursor)) ?? cursor
        showClicks = (try? values.decodeIfPresent(Bool.self, forKey: .showClicks)) ?? showClicks
    }
}

struct CaptureRequest: Sendable, Equatable {
    let mode: CaptureMode
    let target: CaptureTarget
    let folder: URL
    let delay: CaptureDelay
    let video: RecordingOptions
    let afterCapture: AfterCapture
    let preview: PreviewStyle
    let format: ImageFormat
    let naming: FileNaming
    /// Screenshot regions only: capture when the drag ends instead of waiting for Return.
    let captureOnRelease: Bool
    var previousRegion: DisplayRegion?

    init(mode: CaptureMode, target: CaptureTarget, folder: URL, delay: CaptureDelay = .none,
         video: RecordingOptions = RecordingOptions(), afterCapture: AfterCapture = .save,
         preview: PreviewStyle = .none, format: ImageFormat = .png, naming: FileNaming = FileNaming(),
         captureOnRelease: Bool = true, previousRegion: DisplayRegion? = nil) {
        self.mode = mode
        self.target = target
        self.folder = folder
        self.delay = delay
        self.video = video
        self.afterCapture = afterCapture
        self.preview = preview
        self.format = format
        self.naming = naming
        self.captureOnRelease = captureOnRelease
        self.previousRegion = previousRegion
    }

    /// Clipboard-only screenshots are written to a private temporary folder so they can
    /// still be previewed, dragged, or saved later. Everything else goes to the save folder.
    var destination: URL {
        mode == .screenshot && afterCapture == .copyOnly ? MediaStore.clipboardFolder : folder
    }
    var copiesImage: Bool { mode == .screenshot && afterCapture.copies }
}

struct CapturedMedia: Equatable, Identifiable, Sendable {
    let url: URL
    let pixels: PixelSize
    let byteCount: Int64
    let movie: MovieInfo?
    var id: URL { url }
    var isImage: Bool { movie == nil }
    /// False for a clipboard-only screenshot that still lives in the temporary folder.
    var isSaved: Bool {
        url.deletingLastPathComponent().standardizedFileURL.path
            != MediaStore.clipboardFolder.standardizedFileURL.path
    }
    var name: String { url.lastPathComponent }
    var sizeText: String { ByteCountFormatter.string(fromByteCount: byteCount, countStyle: .file) }
}

struct MovieInfo: Equatable, Sendable {
    let pixels: PixelSize
    let duration: TimeInterval
    let audioTracks: Int
    let nominalFPS: Float
}

/// SCRecordingOutput can batch updates. A flat sample is a reason to check progress,
/// never proof that the source stopped or that a movie should be ended.
struct AudioProgressMonitor {
    private var lastAdvance: SuspendingClock.Instant?
    private var longest: TimeInterval = 0
    private var largest: Int64 = 0

    mutating func observe(_ status: RecordingStatus, at now: SuspendingClock.Instant) -> Bool {
        if lastAdvance == nil || status.elapsed > longest || status.bytes > largest {
            lastAdvance = now
            longest = max(longest, status.elapsed)
            largest = max(largest, status.bytes)
        }
        guard let lastAdvance else { return false }
        return lastAdvance.duration(to: now) >= .seconds(12)
    }
}

struct RecordingStatus: Equatable, Sendable {
    var elapsed: TimeInterval = 0
    var bytes: Int64 = 0
    var isStalled = false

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
    case unsupportedFormat
    /// ScreenCaptureKit stopped the stream for storage. Seen with free space on the save volume
    /// when macOS was purging the startup disk.
    case lowSystemStorage
    case systemStopped
    /// The recorder's writer failed. Seen when the save folder's drive was disconnected and when
    /// the disk filled before the low-disk stop.
    case movieNotWritten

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
        case .pngEncoding: "The image could not be saved completely. Check the save folder and free space."
        case .unsupportedOutput: "H.264 recording in a QuickTime movie is unavailable on this Mac."
        case .invalidMovie: "The recording could not be verified. It may be incomplete."
        case .missingAudio: "No audio track was found in the recording. Check the audio inputs and try again."
        case .unexpectedAudio: "An unexpected audio track was found. Check the file before sharing."
        case .timeout: "The recorder did not finish in time. The file may be incomplete."
        case .unsupportedFormat: "This Mac can’t write that image format. Choose PNG in Settings → General."
        case .lowSystemStorage:
            "macOS stopped the recording because storage is running low. Free up space on the startup disk and on the disk with your save folder."
        case .systemStopped: "macOS stopped the recording. Start a new recording to continue."
        case .movieNotWritten:
            "The recording could not be written to the save folder. Check that its disk is connected and has free space."
        case .recording(let detail): detail
        case .save(let detail, let location): "\(detail)\n\nCheck the unfinished file at \(location.path)."
        }
    }

    var recoveryURL: URL? {
        if case .save(_, let url) = self { return url }
        return nil
    }
}
