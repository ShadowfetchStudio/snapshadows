import Darwin
import Foundation
import ImageIO
import UniformTypeIdentifiers

struct DiskPolicy: Sendable {
    var beginBytes: Int64 = 256 * 1024 * 1024
    var stopBytes: Int64 = 128 * 1024 * 1024

    func check(_ available: Int64?, starting: Bool) throws {
        guard let available else { throw CaptureIssue.notWritable }
        if available < (starting ? beginBytes : stopBytes) { throw CaptureIssue.insufficientDisk }
    }
}

struct StagedFile: Sendable {
    let url: URL
    let baseName: String

    init(folder: URL, mode: CaptureMode, now: Date = Date()) {
        let stamp = DateFormatter()
        stamp.locale = Locale(identifier: "en_US_POSIX")
        stamp.calendar = Calendar(identifier: .gregorian)
        stamp.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        let kind = mode == .screenshot ? "Screenshot" : "Recording"
        let suffix = mode == .screenshot ? "png" : "mov"
        baseName = "\(kind) \(stamp.string(from: now))"
        url = folder.appendingPathComponent("\(Self.prefix)\(UUID().uuidString).partial.\(suffix)")
    }

    static let prefix = "SnapShadows-"

    /// Matches only names this type creates: the prefix, a UUID and a partial suffix.
    static func isStagedName(_ name: String) -> Bool {
        guard name.hasPrefix(prefix) else { return false }
        let parts = name.dropFirst(prefix.count).split(separator: ".", omittingEmptySubsequences: false)
        return parts.count == 3 && UUID(uuidString: String(parts[0])) != nil
            && parts[1] == "partial" && ["png", "mov"].contains(parts[2])
    }

    func destination(index: Int) -> URL {
        let suffix = index == 1 ? "" : " (\(index))"
        return url.deletingLastPathComponent().appendingPathComponent(baseName + suffix)
            .appendingPathExtension(url.pathExtension)
    }

    func preserving(_ error: Error) -> Error {
        guard FileManager.default.fileExists(atPath: url.path) else { return error }
        if case .save = error as? CaptureIssue { return error }
        return CaptureIssue.save(error.localizedDescription, url)
    }
}

protocol MediaStoring: Sendable {
    func validate(_ folder: URL, recording: Bool) async throws
    func checkRecordingSpace(_ folder: URL) async throws
    func savePNG(_ image: CGImage, in folder: URL) async throws -> CapturedMedia
    func finish(_ file: StagedFile, movie: MovieInfo) async throws -> CapturedMedia
}

/// All encoding and file operations are serialized away from the main actor.
actor MediaStore: MediaStoring {
    typealias Capacity = @Sendable (URL) throws -> Int64?
    private let capacity: Capacity
    private let policy: DiskPolicy

    nonisolated static var defaultFolder: URL {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let pictures = FileManager.default.urls(for: .picturesDirectory, in: .userDomainMask).first
        return (pictures ?? home).appendingPathComponent("SnapShadows", isDirectory: true)
    }

    init(policy: DiskPolicy = DiskPolicy(), capacity: @escaping Capacity = MediaStore.availableBytes) {
        self.policy = policy
        self.capacity = capacity
    }

    /// Staged files from an earlier session that never reached their final name, oldest first.
    /// They are listed so the user can inspect them. SnapShadows never deletes them.
    nonisolated static func unfinishedFiles(in folder: URL) -> [URL] {
        let keys: [URLResourceKey] = [.isRegularFileKey, .contentModificationDateKey]
        guard let items = try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]
        ) else { return [] }
        let staged = items.compactMap { url -> (URL, Date)? in
            let name = url.lastPathComponent
            guard StagedFile.isStagedName(name),
                  let values = try? url.resourceValues(forKeys: Set(keys)),
                  values.isRegularFile == true else { return nil }
            return (url, values.contentModificationDate ?? .distantPast)
        }
        return staged.sorted { $0.1 < $1.1 }.map(\.0)
    }

    nonisolated static func availableBytes(at url: URL) throws -> Int64? {
        let values = try url.resourceValues(forKeys: [.volumeAvailableCapacityKey, .volumeAvailableCapacityForImportantUsageKey])
        return values.volumeAvailableCapacity.map { Int64($0) } ?? values.volumeAvailableCapacityForImportantUsage
    }

    func validate(_ folder: URL, recording: Bool) throws {
        guard folder.isFileURL else { throw CaptureIssue.notWritable }
        let manager = FileManager.default
        if folder.standardizedFileURL == Self.defaultFolder.standardizedFileURL {
            do { try manager.createDirectory(at: folder, withIntermediateDirectories: true) }
            catch { throw CaptureIssue.notWritable }
        }
        var directory: ObjCBool = false
        guard manager.fileExists(atPath: folder.path, isDirectory: &directory),
              directory.boolValue, manager.isWritableFile(atPath: folder.path) else {
            throw CaptureIssue.notWritable
        }
        if recording { try policy.check(capacity(folder), starting: true) }
    }

    func checkRecordingSpace(_ folder: URL) throws {
        try policy.check(capacity(folder), starting: false)
    }

    func savePNG(_ image: CGImage, in folder: URL) throws -> CapturedMedia {
        try validate(folder, recording: false)
        let staged = StagedFile(folder: folder, mode: .screenshot)
        do {
            guard let output = CGImageDestinationCreateWithURL(staged.url as CFURL, UTType.png.identifier as CFString, 1, nil)
            else { throw CaptureIssue.pngEncoding }
            CGImageDestinationAddImage(output, image, nil)
            guard CGImageDestinationFinalize(output),
                  let source = CGImageSourceCreateWithURL(staged.url as CFURL, nil),
                  CGImageSourceGetStatus(source) == .statusComplete,
                  let decoded = CGImageSourceCreateImageAtIndex(source, 0, nil),
                  decoded.width == image.width, decoded.height == image.height,
                  CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete
            else { throw CaptureIssue.pngEncoding }
            let pixels = PixelSize(width: image.width, height: image.height)
            return try publish(staged, pixels: pixels, movie: nil)
        } catch {
            throw staged.preserving(error)
        }
    }

    func finish(_ file: StagedFile, movie: MovieInfo) throws -> CapturedMedia {
        try publish(file, pixels: movie.pixels, movie: movie)
    }

    /// Keep staging and destination on one volume. Exclusive rename prevents a Finder save,
    /// another process, or two captures in the same second from overwriting existing media.
    private func publish(_ file: StagedFile, pixels: PixelSize, movie: MovieInfo?) throws -> CapturedMedia {
        do {
            let attributes = try FileManager.default.attributesOfItem(atPath: file.url.path)
            guard let bytes = (attributes[.size] as? NSNumber)?.int64Value, bytes > 0 else {
                throw movie == nil ? CaptureIssue.pngEncoding : CaptureIssue.invalidMovie
            }
            for index in 1...10_000 {
                let destination = file.destination(index: index)
                if renamex_np(file.url.path, destination.path, UInt32(RENAME_EXCL)) == 0 {
                    return CapturedMedia(url: destination, pixels: pixels, byteCount: bytes, movie: movie)
                }
                let code = errno
                if code == EEXIST { continue }
                throw POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)
            }
            throw CocoaError(.fileWriteFileExists)
        } catch {
            throw file.preserving(error)
        }
    }
}
