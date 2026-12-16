import AVFoundation
import CoreMedia
import CoreVideo
import ImageIO
import XCTest
@testable import SnapShadows

enum TestFolder {
    static func make() throws -> URL {
        let manager = FileManager.default
        let root = manager.temporaryDirectory
        let folder = root.appendingPathComponent("SnapShadows-Tests-\(UUID().uuidString)", isDirectory: true)
        try manager.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }
}

final class MediaStoreTests: XCTestCase {
    @MainActor
    func testRapidRefreshKeepsOnlyCurrentFolder() async throws {
        let root = try TestFolder.make()
        defer { try? FileManager.default.removeItem(at: root) }
        let model = AppModel(defaults: MemoryPreferences())
        let current = root.appendingPathComponent("Current", isDirectory: true)
        try FileManager.default.createDirectory(at: current, withIntermediateDirectories: true)
        let filename = "Screenshot 2026-12-15 at 03.04.05.png"
        for folder in [root, current] {
            try Data().write(to: folder.appendingPathComponent(filename))
        }
        for index in 0..<100 {
            model.preferences.values.folder = index.isMultiple(of: 2) ? root : current
            model.refreshHistory(coalesce: true)
            await Task.yield()
        }
        for _ in 0..<100 where model.recent.isEmpty {
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertEqual(model.recent.map(\.lastPathComponent), [filename])
        XCTAssertEqual(model.recent.first?.deletingLastPathComponent().lastPathComponent, "Current")
    }

    @MainActor
    func testRecentLatencyAfterPublication() async throws {
        for coalesce in [true, false] {
            try await measureHistory(coalesce: coalesce)
        }
    }

    @MainActor
    private func measureHistory(coalesce: Bool) async throws {
        let folder = try TestFolder.make()
        defer { try? FileManager.default.removeItem(at: folder) }
        let model = AppModel(defaults: MemoryPreferences())
        model.preferences.values.folder = folder
        var samples: [Double] = []
        for index in 0..<10 {
            let file = folder.appendingPathComponent("Screenshot 2026-12-15 at 00.00.0\(index).png")
            try Data([1]).write(to: file)
            let start = DispatchTime.now().uptimeNanoseconds
            model.refreshHistory(coalesce: coalesce)
            for _ in 0..<500 {
                if model.recent.contains(where: { $0.lastPathComponent == file.lastPathComponent }) { break }
                try await Task.sleep(for: .milliseconds(2))
            }
            XCTAssertTrue(model.recent.contains(where: { $0.lastPathComponent == file.lastPathComponent }))
            samples.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6)
        }
        samples.sort()
        print("Publication to Recent, coalesced=\(coalesce), median ms", (samples[4] + samples[5]) / 2)
    }

    func testDiskThresholdsAndUnknownCapacity() throws {
        let policy = DiskPolicy(beginBytes: 100, stopBytes: 25)
        XCTAssertNoThrow(try policy.check(100, starting: true))
        XCTAssertThrowsError(try policy.check(99, starting: true))
        XCTAssertNoThrow(try policy.check(25, starting: false))
        XCTAssertThrowsError(try policy.check(24, starting: false))
        XCTAssertThrowsError(try policy.check(nil, starting: true))
    }

    /// A recording checks the same folder URL every 3 s from the store's threads, which have no run
    /// loop to clear URL resource caches. A cached value hid a filling disk until the movie broke.
    func testFreeSpaceIsReadFreshForTheSameFolderURL() async throws {
        let folder = try TestFolder.make()
        defer { try? FileManager.default.removeItem(at: folder) }
        let (before, after) = try await Task.detached { () -> (Int64, Int64) in
            let before = try XCTUnwrap(MediaStore.availableBytes(at: folder))
            let filler = folder.appendingPathComponent("filler.bin")
            XCTAssertTrue(FileManager.default.createFile(atPath: filler.path, contents: nil))
            let handle = try FileHandle(forWritingTo: filler)
            let chunk = Data(repeating: 0xA5, count: 1 << 20)
            for _ in 0..<128 { try handle.write(contentsOf: chunk) }
            try handle.synchronize()
            try handle.close()
            return (before, try XCTUnwrap(MediaStore.availableBytes(at: folder)))
        }.value
        // Other processes may write meanwhile, which only widens the gap.
        XCTAssertGreaterThan(before - after, 64 << 20, "Free space did not drop after writing 128 MiB")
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

    /// A save folder on a drive that was pulled out can't report its free space at all. Say the
    /// folder is unavailable rather than showing Foundation's "couldn't be opened" message.
    func testDisconnectedFolderReadsAsUnavailable() async throws {
        let folder = try TestFolder.make()
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = MediaStore(capacity: { _ in throw CocoaError(.fileReadNoSuchFile) })
        do {
            try await store.validate(folder, recording: true)
            XCTFail("Should reject a folder whose volume can't be read")
        } catch { XCTAssertEqual(error as? CaptureIssue, .notWritable, "\(error)") }
        do {
            try await store.checkRecordingSpace(folder)
            XCTFail("Should stop a recording whose volume disappeared")
        } catch { XCTAssertEqual(error as? CaptureIssue, .notWritable, "\(error)") }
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

final class UnfinishedFileTests: XCTestCase {
    func testOnlyStagedNamesAreRecognized() {
        let id = UUID().uuidString
        XCTAssertTrue(StagedFile.isStagedName("SnapShadows-\(id).partial.mov"))
        XCTAssertTrue(StagedFile.isStagedName("SnapShadows-\(id).partial.png"))
        XCTAssertFalse(StagedFile.isStagedName("SnapShadows-\(id).mov"))
        XCTAssertFalse(StagedFile.isStagedName("SnapShadows-notauuid.partial.mov"))
        XCTAssertFalse(StagedFile.isStagedName("SnapShadows-\(id).partial.mov.txt"))
        XCTAssertFalse(StagedFile.isStagedName("Recording 2026-12-15 at 02.12.18.mov"))
        XCTAssertFalse(StagedFile.isStagedName("Other-\(id).partial.mov"))
        let staged = StagedFile(folder: URL(fileURLWithPath: "/tmp"), mode: .recording)
        XCTAssertTrue(StagedFile.isStagedName(staged.url.lastPathComponent))
    }

    func testLeftoversAreListedOldestFirstAndNeverRemoved() throws {
        let folder = try TestFolder.make()
        defer { try? FileManager.default.removeItem(at: folder) }
        let manager = FileManager.default
        let older = StagedFile(folder: folder, mode: .recording).url
        let newer = StagedFile(folder: folder, mode: .screenshot).url
        try Data("a".utf8).write(to: older)
        try Data("b".utf8).write(to: newer)
        try manager.setAttributes([.modificationDate: Date(timeIntervalSinceNow: -600)], ofItemAtPath: older.path)
        try Data("c".utf8).write(to: folder.appendingPathComponent("Recording 2026-12-15 at 02.12.18.mov"))
        try manager.createDirectory(at: folder.appendingPathComponent("SnapShadows-\(UUID().uuidString).partial.mov"),
                                    withIntermediateDirectories: false)

        let snapshot = MediaStore.history(in: folder)
        XCTAssertEqual(snapshot.recent.map(\.lastPathComponent), ["Recording 2026-12-15 at 02.12.18.mov"])
        XCTAssertEqual(snapshot.unfinished, MediaStore.unfinishedFiles(in: folder))
        let found = snapshot.unfinished
        XCTAssertEqual(found.map(\.lastPathComponent), [older.lastPathComponent, newer.lastPathComponent])
        XCTAssertEqual(try manager.contentsOfDirectory(atPath: folder.path).count, 4)
        XCTAssertEqual(MediaStore.unfinishedFiles(in: folder.appendingPathComponent("missing")), [])
    }

    /// R2-D3 (closes R1 D9): A capture older than 400 newer unrelated media files in the save folder
    /// must still be discovered by Recent Captures instead of disappearing silently.
    func testRecentCapturesFindsTaggedCaptureBehindMoreThan400UnrelatedFiles() throws {
        let folder = try TestFolder.make()
        defer { try? FileManager.default.removeItem(at: folder) }
        let manager = FileManager.default
        let capture = folder.appendingPathComponent("My Shot.png")
        try Data("shot".utf8).write(to: capture)
        CaptureTag.mark(capture)
        try manager.setAttributes([.creationDate: Date(timeIntervalSinceNow: -3600)], ofItemAtPath: capture.path)

        let newerDate = Date()
        for i in 0..<450 {
            let unrelated = folder.appendingPathComponent("unrelated-\(i).png")
            try Data("x".utf8).write(to: unrelated)
            try manager.setAttributes([.creationDate: newerDate.addingTimeInterval(Double(i) * 0.01)], ofItemAtPath: unrelated.path)
        }

        let recent = MediaStore.recentCaptures(in: folder)
        XCTAssertEqual(recent.map(\.lastPathComponent), ["My Shot.png"])
    }

    /// R2-D4: A playable `.partial.mov` (e.g. finalized by replayd after a crash) can be promoted
    /// into a regular recording via exclusive rename, while corrupt partials are left untouched.
    func testRecoverUnfinishedPublishesPlayablePartialAndPreservesCorruptPartial() async throws {
        let folder = try TestFolder.make()
        defer { try? FileManager.default.removeItem(at: folder) }

        let playablePartial = StagedFile(folder: folder, mode: .recording).url
        try await writeMinimalH264Movie(to: playablePartial, width: 64, height: 64)

        let corruptPartial = StagedFile(folder: folder, mode: .recording).url
        try Data([0, 0, 0, 20, 0x66, 0x74, 0x79, 0x70]).write(to: corruptPartial)

        let store = MediaStore()
        let recovered = try await store.recoverUnfinished(playablePartial, naming: FileNaming("Recovered {date}"))
        XCTAssertTrue(recovered.url.lastPathComponent.hasPrefix("Recovered "))
        XCTAssertEqual(recovered.url.pathExtension, "mov")
        XCTAssertEqual(recovered.pixels, PixelSize(width: 64, height: 64))
        XCTAssertTrue(CaptureTag.isMarked(recovered.url))
        XCTAssertFalse(FileManager.default.fileExists(atPath: playablePartial.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: recovered.url.path))

        do {
            _ = try await store.recoverUnfinished(corruptPartial)
            XCTFail("Corrupt partial must not be published")
        } catch {
            XCTAssertTrue(FileManager.default.fileExists(atPath: corruptPartial.path),
                          "Corrupt partial must be preserved untouched")
        }

        // Non-staged files must be rejected without touching them.
        do {
            _ = try await store.recoverUnfinished(recovered.url)
            XCTFail("Already-published recording must not be treated as staged")
        } catch {
            XCTAssertTrue(FileManager.default.fileExists(atPath: recovered.url.path))
        }
    }

    private func writeMinimalH264Movie(to url: URL, width: Int, height: Int) async throws {
        let writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        let settings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height
        ]
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: width,
                kCVPixelBufferHeightKey as String: height
            ]
        )
        writer.add(input)
        XCTAssertTrue(writer.startWriting())
        writer.startSession(atSourceTime: .zero)

        var buffer: CVPixelBuffer?
        let status = CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, nil, &buffer)
        XCTAssertEqual(status, kCVReturnSuccess)
        let pixelBuffer = try XCTUnwrap(buffer)
        CVPixelBufferLockBaseAddress(pixelBuffer, [])
        if let base = CVPixelBufferGetBaseAddress(pixelBuffer) {
            memset(base, 0x80, CVPixelBufferGetBytesPerRow(pixelBuffer) * height)
        }
        CVPixelBufferUnlockBaseAddress(pixelBuffer, [])

        for frame in 0..<4 {
            while !input.isReadyForMoreMediaData {
                try await Task.sleep(for: .milliseconds(5))
            }
            XCTAssertTrue(adaptor.append(pixelBuffer, withPresentationTime: CMTime(value: Int64(frame), timescale: 30)))
        }
        input.markAsFinished()
        await writer.finishWriting()
        XCTAssertEqual(writer.status, .completed, "Writer failed: \(String(describing: writer.error))")
    }
}
