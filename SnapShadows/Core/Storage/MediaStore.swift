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

    init(folder: URL, mode: CaptureMode, format: ImageFormat = .png, naming: FileNaming = FileNaming(),
         target: CaptureTarget? = nil, now: Date = Date()) {
        let suffix = mode == .screenshot ? format.fileExtension : "mov"
        self.init(folder: folder, baseName: naming.baseName(mode: mode, target: target, date: now),
                  fileExtension: suffix)
    }

    init(folder: URL, baseName: String, fileExtension: String) {
        self.baseName = baseName
        url = folder.appendingPathComponent("\(Self.prefix)\(UUID().uuidString).partial.\(fileExtension)")
    }

    static let prefix = "SnapShadows-"
    static let stagedExtensions: Set<String> = ["png", "jpg", "heic", "mov"]

    /// Matches only names this type creates: the prefix, a UUID and a partial suffix.
    static func isStagedName(_ name: String) -> Bool {
        guard name.hasPrefix(prefix) else { return false }
        let parts = name.dropFirst(prefix.count).split(separator: ".", omittingEmptySubsequences: false)
        return parts.count == 3 && UUID(uuidString: String(parts[0])) != nil
            && parts[1] == "partial" && stagedExtensions.contains(String(parts[2]))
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
    func saveImage(_ image: CGImage, in folder: URL, format: ImageFormat, naming: FileNaming,
                   target: CaptureTarget?) async throws -> CapturedMedia
    func finish(_ file: StagedFile, movie: MovieInfo) async throws -> CapturedMedia
}

/// Published captures carry an extended attribute so Recent Captures can find them
/// in any folder, whatever their file name pattern. Nothing else reads or depends on it.
enum CaptureTag {
    static let name = "studio.shadowfetch.snapshadows.capture"

    static func mark(_ url: URL) {
        let value: [UInt8] = [0x31]
        _ = url.withUnsafeFileSystemRepresentation { path in
            guard let path else { return Int32(-1) }
            return setxattr(path, name, value, value.count, 0, 0)
        }
    }

    static func isMarked(_ url: URL) -> Bool {
        url.withUnsafeFileSystemRepresentation { path in
            guard let path else { return false }
            return getxattr(path, name, nil, 0, 0, 0) >= 0
        }
    }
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

    /// Clipboard-only screenshots. macOS clears the temporary folder on its own schedule.
    nonisolated static var clipboardFolder: URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("SnapShadows Clipboard", isDirectory: true)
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

    /// The newest finished captures in a folder, newest first. A file qualifies when it carries
    /// the capture tag, or when it uses the 0.1 naming scheme (saved before tags existed).
    nonisolated static func recentCaptures(in folder: URL, limit: Int = 6) -> [URL] {
        let keys: [URLResourceKey] = [.isRegularFileKey, .creationDateKey]
        guard limit > 0, let items = try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]
        ) else { return [] }
        let media = ImageFormat.readableExtensions.union(["mov"])
        let candidates = items.compactMap { url -> (URL, Date)? in
            let name = url.lastPathComponent
            guard media.contains(url.pathExtension.lowercased()), !StagedFile.isStagedName(name),
                  let values = try? url.resourceValues(forKeys: Set(keys)),
                  values.isRegularFile == true else { return nil }
            return (url, values.creationDate ?? .distantPast)
        }.sorted { $0.1 > $1.1 }
        var found: [URL] = []
        // Bound the attribute reads in very large folders such as the Desktop.
        for (url, _) in candidates.prefix(400) where found.count < limit {
            if CaptureTag.isMarked(url) || isLegacyName(url.lastPathComponent) { found.append(url) }
        }
        return found
    }

    nonisolated static func isLegacyName(_ name: String) -> Bool {
        name.range(of: #"^(Screenshot|Recording) \d{4}-\d{2}-\d{2} at \d{2}\.\d{2}\.\d{2}( \(\d+\))?\.(png|mov)$"#,
                   options: .regularExpression) != nil
    }

    nonisolated static func availableBytes(at url: URL) throws -> Int64? {
        let values = try url.resourceValues(forKeys: [.volumeAvailableCapacityKey, .volumeAvailableCapacityForImportantUsageKey])
        return values.volumeAvailableCapacity.map { Int64($0) } ?? values.volumeAvailableCapacityForImportantUsage
    }

    func validate(_ folder: URL, recording: Bool) throws {
        guard folder.isFileURL else { throw CaptureIssue.notWritable }
        let manager = FileManager.default
        let standard = folder.standardizedFileURL
        if standard == Self.defaultFolder.standardizedFileURL || standard == Self.clipboardFolder.standardizedFileURL {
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

    private static let writableTypes = Set(CGImageDestinationCopyTypeIdentifiers() as? [String] ?? [])

    nonisolated static func canWrite(_ format: ImageFormat) -> Bool {
        writableTypes.contains(format.typeIdentifier)
    }

    func saveImage(_ image: CGImage, in folder: URL, format: ImageFormat = .png, naming: FileNaming = FileNaming(),
                   target: CaptureTarget? = nil) throws -> CapturedMedia {
        try validate(folder, recording: false)
        guard Self.canWrite(format) else { throw CaptureIssue.unsupportedFormat }
        let staged = StagedFile(folder: folder, mode: .screenshot, format: format, naming: naming, target: target)
        do {
            guard let output = CGImageDestinationCreateWithURL(staged.url as CFURL, format.typeIdentifier as CFString, 1, nil)
            else { throw CaptureIssue.pngEncoding }
            let properties: [CFString: Any] = format == .png ? [:] : [kCGImageDestinationLossyCompressionQuality: 0.9]
            CGImageDestinationAddImage(output, image, properties as CFDictionary)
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

    /// Kept for the live probe and tests written against 0.1.
    func savePNG(_ image: CGImage, in folder: URL) throws -> CapturedMedia {
        try saveImage(image, in: folder, format: .png, naming: FileNaming(), target: nil)
    }

    /// Saves a clipboard-only screenshot into the capture folder under its original name.
    /// The temporary copy is removed only after the saved file is in place.
    func adopt(_ media: CapturedMedia, into folder: URL) throws -> CapturedMedia {
        try validate(folder, recording: false)
        let staged = StagedFile(folder: folder, baseName: media.url.deletingPathExtension().lastPathComponent,
                                fileExtension: media.url.pathExtension)
        do {
            try FileManager.default.copyItem(at: media.url, to: staged.url)
            let saved = try publish(staged, pixels: media.pixels, movie: media.movie)
            if !media.isSaved { try? FileManager.default.removeItem(at: media.url) }
            return saved
        } catch {
            // Never delete a staged file. The original stays where it was either way.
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
                    CaptureTag.mark(destination)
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
