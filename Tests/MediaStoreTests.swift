import ImageIO
import XCTest
@testable import SnapShadows

enum TestFolder {
    static func make() throws -> URL {
        let manager = FileManager.default
        let root = ProcessInfo.processInfo.environment["SNAP_TEST_ROOT"].map {
            URL(fileURLWithPath: $0, isDirectory: true)
        } ?? manager.temporaryDirectory
        let folder = root.appendingPathComponent("SnapShadows-Tests-\(UUID().uuidString)", isDirectory: true)
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }
}

final class MediaStoreTests: XCTestCase {
    func testDiskThresholdsAndUnknownCapacity() throws {
        let policy = DiskPolicy(beginBytes: 100, stopBytes: 25)
        XCTAssertNoThrow(try policy.check(100, starting: true))
        XCTAssertThrowsError(try policy.check(99, starting: true))
        XCTAssertNoThrow(try policy.check(25, starting: false))
        XCTAssertThrowsError(try policy.check(24, starting: false))
        XCTAssertThrowsError(try policy.check(nil, starting: true))
    }

    @MainActor
    func testPNGCanBeDecodedAtExactPixelSize() async throws {
        let folder = try TestFolder.make()
        defer { try? FileManager.default.removeItem(at: folder) }
        let bitmap = try XCTUnwrap(CGContext(data: nil, width: 73, height: 41, bitsPerComponent: 8,
                                             bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        bitmap.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
        bitmap.fill(CGRect(x: 0, y: 0, width: 73, height: 41))
        let image = try XCTUnwrap(bitmap.makeImage())
        let result = try await MediaStore().savePNG(image, in: folder)
        let source = try XCTUnwrap(CGImageSourceCreateWithURL(result.url as CFURL, nil))
        let decoded = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
        XCTAssertEqual(decoded.width, 73)
        XCTAssertEqual(decoded.height, 41)
        XCTAssertTrue(result.isImage)
        XCTAssertEqual(result.url.pathExtension, "png")
        XCTAssertGreaterThan(result.byteCount, 0)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path).count, 1)
    }

    @MainActor
    func testExclusiveMoveResolvesCollisionAndPreservesExistingMedia() async throws {
        let folder = try TestFolder.make()
        defer { try? FileManager.default.removeItem(at: folder) }
        let original = Data("existing bytes".utf8)
        let incoming = Data("new bytes".utf8)
        let file = StagedFile(folder: folder, mode: .recording)
        try original.write(to: file.destination(index: 1))
        try incoming.write(to: file.url)
        let info = MovieInfo(pixels: .init(width: 1280, height: 720), duration: 3, audioTracks: 0, nominalFPS: 30)
        let saved = try await MediaStore().finish(file, movie: info)
        XCTAssertEqual(saved.url, file.destination(index: 2))
        XCTAssertEqual(try Data(contentsOf: file.destination(index: 1)), original)
        XCTAssertEqual(try Data(contentsOf: saved.url), incoming)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.url.path))
    }

    @MainActor
    func testUnavailableFolderAndDiskShortage() async throws {
        let folder = try TestFolder.make()
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = MediaStore(capacity: { _ in 0 })
        do {
            try await store.validate(folder.appendingPathComponent("absent"), recording: false)
            XCTFail("User-selected folders must not be silently recreated")
        } catch { XCTAssertEqual(error as? CaptureIssue, .notWritable) }
        do {
            try await store.validate(folder, recording: true)
            XCTFail("Should reject an already full volume")
        } catch { XCTAssertEqual(error as? CaptureIssue, .insufficientDisk) }
        do {
            try await store.checkRecordingSpace(folder)
            XCTFail("Should stop with room for finalization")
        } catch { XCTAssertEqual(error as? CaptureIssue, .insufficientDisk) }
    }

    @MainActor
    func testEmptyMovieCannotBePublished() async throws {
        let folder = try TestFolder.make()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = StagedFile(folder: folder, mode: .recording)
        try Data().write(to: file.url)
        let info = MovieInfo(pixels: .init(width: 1280, height: 720), duration: 2, audioTracks: 0, nominalFPS: 30)
        do {
            _ = try await MediaStore().finish(file, movie: info)
            XCTFail("Empty file was published")
        } catch {
            XCTAssertEqual((error as? CaptureIssue)?.recoveryURL, file.url)
            XCTAssertTrue(FileManager.default.fileExists(atPath: file.url.path))
        }
    }
}
