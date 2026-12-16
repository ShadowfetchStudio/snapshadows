import AppKit
import ImageIO
import XCTest
@testable import SnapShadows

private func solidImage(width: Int = 64, height: Int = 48) throws -> CGImage {
    let context = try XCTUnwrap(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                          space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    context.setFillColor(red: 0.1, green: 0.5, blue: 0.9, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    return try XCTUnwrap(context.makeImage())
}

final class FilesAndSettingsTests: XCTestCase {
    /// Guard for this cycle's new settings: the synthesized decoder fails on 0.1 data that lacks
    /// the new keys, which would silently reset every preference, including the save folder.
    @MainActor
    func testSettingsFromVersion01SurviveTheUpgrade() throws {
        let memory = MemoryPreferences()
        let legacy = #"{"folder":"file:///Users/test/Shots/","delay":5,"video":{"preset":720,"systemAudio":true,"microphone":false,"cursor":false},"copyPNG":true,"showPreview":false}"#
        memory.set(Data(legacy.utf8), forKey: "capturePreferences.v1")
        let values = Preferences(defaults: memory).values
        XCTAssertEqual(values.folder, URL(string: "file:///Users/test/Shots/"))
        XCTAssertEqual(values.delay, .five)
        XCTAssertEqual(values.video.preset, .hd)
        XCTAssertTrue(values.video.systemAudio)
        XCTAssertFalse(values.video.cursor)
        XCTAssertEqual(values.video.frameRate, .thirty)
        XCTAssertFalse(values.video.showClicks)
        XCTAssertEqual(values.afterCapture, .saveAndCopy)
        XCTAssertEqual(values.preview, .none)
        XCTAssertEqual(values.format, .png)
        XCTAssertEqual(values.filenamePattern, FileNaming.standardPattern)

        // An unknown value from a newer version resets only that one setting.
        let future = #"{"delay":3,"format":"webp","afterCapture":"copyOnly","video":{"preset":0,"frameRate":60,"showClicks":true}}"#
        memory.set(Data(future.utf8), forKey: "capturePreferences.v1")
        let newer = Preferences(defaults: memory).values
        XCTAssertEqual(newer.delay, .three)
        XCTAssertEqual(newer.format, .png)
        XCTAssertEqual(newer.afterCapture, .copyOnly)
        XCTAssertEqual(newer.video.preset, .native)
        XCTAssertEqual(newer.video.frameRate, .sixty)
        XCTAssertTrue(newer.video.showClicks)

        let prefs = Preferences(defaults: memory)
        prefs.values.filenamePattern = "{date} {type}"
        prefs.values.format = .jpeg
        XCTAssertEqual(Preferences(defaults: memory).values, prefs.values)
    }

    func testFileNamesFollowThePatternAndStaySafe() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let date = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 5, hour: 4, minute: 7, second: 9)))
        XCTAssertEqual(FileNaming().baseName(mode: .screenshot, target: .region, date: date),
                       "Screenshot 2026-12-05 at 04.07.09")
        XCTAssertEqual(FileNaming("{type} {target}").baseName(mode: .recording, target: .window, date: date),
                       "Recording Window")
        XCTAssertEqual(FileNaming("{target}/{type}:x").baseName(mode: .screenshot, target: .display, date: date),
                       "Display-Screenshot-x")
        XCTAssertEqual(FileNaming("..hidden {date}").baseName(mode: .screenshot, target: nil, date: date),
                       "hidden 2026-12-05")
        let fallback = "Screenshot 2026-12-05 at 04.07.09"
        XCTAssertEqual(FileNaming("   ").baseName(mode: .screenshot, target: nil, date: date), fallback)
        XCTAssertEqual(FileNaming("SnapShadows-{date}").baseName(mode: .screenshot, target: nil, date: date), fallback)
        XCTAssertLessThanOrEqual(FileNaming(String(repeating: "a", count: 500))
            .baseName(mode: .screenshot, target: nil, date: date).count, 200)
        // Bidirectional override characters (e.g. U+202E RLO) must be stripped so custom patterns can't spoof extensions.
        let spoofed = FileNaming("Shot \u{202E}gnp.exe").baseName(mode: .screenshot, target: nil, date: date)
        XCTAssertFalse(spoofed.unicodeScalars.contains { (0x202A...0x202E).contains($0.value) || (0x2066...0x2069).contains($0.value) })
    }

    @MainActor
    func testEveryWritableFormatSavesAtExactSizeAndIsTagged() async throws {
        let folder = try TestFolder.make()
        defer { try? FileManager.default.removeItem(at: folder) }
        let image = try solidImage(width: 73, height: 41)
        for format in ImageFormat.allCases where MediaStore.canWrite(format) {
            let saved = try await MediaStore().saveImage(image, in: folder, format: format,
                                                         naming: FileNaming("{type} \(format.rawValue)"), target: .region)
            XCTAssertEqual(saved.url.lastPathComponent, "Screenshot \(format.rawValue).\(format.fileExtension)")
            let source = try XCTUnwrap(CGImageSourceCreateWithURL(saved.url as CFURL, nil))
            XCTAssertEqual(CGImageSourceGetType(source) as String?, format.typeIdentifier)
            let decoded = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
            XCTAssertEqual(PixelSize(width: decoded.width, height: decoded.height), PixelSize(width: 73, height: 41))
            XCTAssertTrue(CaptureTag.isMarked(saved.url))
            XCTAssertTrue(saved.isSaved)
        }
        XCTAssertTrue(MediaStore.canWrite(.png))
        XCTAssertTrue(MediaStore.canWrite(.jpeg))
    }

    @MainActor
    func testJPEGIsCopiedInItsOwnFormatAndAsPNG() async throws {
        let folder = try TestFolder.make()
        defer { try? FileManager.default.removeItem(at: folder) }
        let saved = try await MediaStore().saveImage(try solidImage(), in: folder, format: .jpeg,
                                                     naming: FileNaming(), target: nil)
        let pasteboard = NSPasteboard(name: .init("SnapShadows.tests.\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        try await ImageFile.copy(saved.url, to: pasteboard)
        XCTAssertNotNil(pasteboard.data(forType: .init("public.jpeg")))
        let png = try XCTUnwrap(pasteboard.data(forType: .png))
        let decoded = try XCTUnwrap(NSBitmapImageRep(data: png))
        XCTAssertEqual(decoded.pixelsWide, 64)
    }

    func testRecentCapturesListTaggedAndLegacyFilesNewestFirst() throws {
        let folder = try TestFolder.make()
        defer { try? FileManager.default.removeItem(at: folder) }
        let manager = FileManager.default
        func file(_ name: String, age: TimeInterval, tag: Bool) throws -> URL {
            let url = folder.appendingPathComponent(name)
            try Data("x".utf8).write(to: url)
            try manager.setAttributes([.creationDate: Date(timeIntervalSinceNow: -age)], ofItemAtPath: url.path)
            if tag { CaptureTag.mark(url) }
            return url
        }
        let tagged = try file("My shot.jpg", age: 10, tag: true)
        let legacy = try file("Recording 2026-12-15 at 02.12.18 (2).mov", age: 60, tag: false)
        _ = try file("notes.png", age: 5, tag: false)
        _ = try file("SnapShadows-\(UUID().uuidString).partial.png", age: 1, tag: true)
        _ = try file("Screenshot 2026-12-15 at 02.12.18.txt", age: 2, tag: false)
        XCTAssertEqual(MediaStore.recentCaptures(in: folder).map(\.lastPathComponent),
                       [tagged.lastPathComponent, legacy.lastPathComponent])
        XCTAssertEqual(MediaStore.recentCaptures(in: folder, limit: 1).map(\.lastPathComponent), [tagged.lastPathComponent])
        XCTAssertEqual(MediaStore.recentCaptures(in: folder.appendingPathComponent("missing")), [])
        XCTAssertTrue(MediaStore.isLegacyName("Screenshot 2026-12-15 at 02.12.18.png"))
        XCTAssertFalse(MediaStore.isLegacyName("Screenshot 2026-12-15.png"))
        XCTAssertTrue(StagedFile.isStagedName("SnapShadows-\(UUID().uuidString).partial.heic"))
    }

    @MainActor
    func testClipboardOnlyScreenshotStaysOutOfTheFolderUntilSaved() async throws {
        let folder = try TestFolder.make()
        defer { try? FileManager.default.removeItem(at: folder) }
        let copyOnly = CaptureRequest(mode: .screenshot, target: .region, folder: folder, afterCapture: .copyOnly)
        XCTAssertEqual(copyOnly.destination, MediaStore.clipboardFolder)
        XCTAssertTrue(copyOnly.copiesImage)
        let recording = CaptureRequest(mode: .recording, target: .region, folder: folder, afterCapture: .copyOnly)
        XCTAssertEqual(recording.destination, folder)
        XCTAssertFalse(recording.copiesImage)
        XCTAssertFalse(CaptureRequest(mode: .screenshot, target: .region, folder: folder).copiesImage)

        let store = MediaStore()
        let temporary = try await store.saveImage(try solidImage(), in: copyOnly.destination, format: .png,
                                                  naming: FileNaming("Clip \(UUID().uuidString)"), target: .region)
        XCTAssertFalse(temporary.isSaved)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), [])
        let saved = try await store.adopt(temporary, into: folder)
        XCTAssertTrue(saved.isSaved)
        XCTAssertEqual(saved.url.deletingLastPathComponent().standardizedFileURL, folder.standardizedFileURL)
        XCTAssertEqual(saved.name, temporary.name)
        XCTAssertEqual(saved.pixels, temporary.pixels)
        XCTAssertTrue(CaptureTag.isMarked(saved.url))
        XCTAssertFalse(FileManager.default.fileExists(atPath: temporary.url.path))
        do {
            _ = try await store.adopt(saved, into: folder.appendingPathComponent("absent"))
            XCTFail("Saving into a missing folder must fail")
        } catch { XCTAssertEqual(error as? CaptureIssue, .notWritable) }
        XCTAssertTrue(FileManager.default.fileExists(atPath: saved.url.path))
    }
}

final class RecordingPolicyTests: XCTestCase {
    func testNativeResolutionKeepsSourcePixelsUpToTheEncoderLimit() throws {
        XCTAssertEqual(try PixelSize(width: 2880, height: 1800).fitted(to: .native), PixelSize(width: 2880, height: 1800))
        XCTAssertEqual(try PixelSize(width: 5120, height: 2880).fitted(to: .native), PixelSize(width: 4096, height: 2304))
        XCTAssertEqual(try PixelSize(width: 1920, height: 1080).fitted(to: .native), PixelSize(width: 1920, height: 1080))
        XCTAssertEqual(FrameRate.thirty.queueDepth, 5)
        XCTAssertEqual(FrameRate.sixty.queueDepth, 8)
        XCTAssertLessThanOrEqual(FrameRate.sixty.queueDepth, 8)
    }

    /// KNOWN_ISSUES fix: a fixed 30 s finalization watchdog could fail a long recording that
    /// was still writing its index, leaving a partial file that would have finished.
    func testFinalizationAllowanceGrowsWithTheRecording() {
        XCTAssertEqual(DirectRecorder.finalizeTimeout(bytes: 0), 30)
        XCTAssertEqual(DirectRecorder.finalizeTimeout(bytes: -5), 30)
        XCTAssertEqual(DirectRecorder.finalizeTimeout(bytes: 1 << 30), 40)
        XCTAssertEqual(DirectRecorder.finalizeTimeout(bytes: 8 << 30), 110)
        XCTAssertEqual(DirectRecorder.finalizeTimeout(bytes: Int64.max), 300)
    }

    /// Fix: in 0.1, Quit during shutdown or log out showed a modal question while recording,
    /// which blocks the log out until someone answers it.
    func testQuitStopsAndSavesWithoutAskingDuringShutdown() {
        XCTAssertEqual(TerminationPlan.decide(.idle, quitPending: false, poweringOff: true), .quitNow)
        XCTAssertEqual(TerminationPlan.decide(.recording, quitPending: false, poweringOff: false), .askThenStop)
        XCTAssertEqual(TerminationPlan.decide(.recording, quitPending: false, poweringOff: true), .stopAndWait)
        XCTAssertEqual(TerminationPlan.decide(.starting, quitPending: false, poweringOff: true), .stopAndWait)
        XCTAssertEqual(TerminationPlan.decide(.selecting, quitPending: false, poweringOff: false), .cancelAndWait)
        XCTAssertEqual(TerminationPlan.decide(.countdown(2), quitPending: false, poweringOff: true), .cancelAndWait)
        XCTAssertEqual(TerminationPlan.decide(.finalizing, quitPending: false, poweringOff: false), .stopAndWait)
        XCTAssertEqual(TerminationPlan.decide(.recording, quitPending: true, poweringOff: false), .keepWaiting)
    }

    @MainActor
    func testStatusItemSymbolsExistAndReflectTheState() {
        let phases: [CapturePhase] = [.idle, .preparing, .selecting, .countdown(3), .saving, .starting, .recording, .finalizing]
        for phase in phases {
            let symbol = StatusController.symbol(for: phase)
            XCTAssertNotNil(NSImage(systemSymbolName: symbol.name, accessibilityDescription: nil), symbol.name)
            XCTAssertFalse(symbol.description.isEmpty)
        }
        XCTAssertNotEqual(StatusController.symbol(for: .recording).name, StatusController.symbol(for: .idle).name)
    }

    @MainActor
    func testDuplicateShortcutNamesTheOtherAction() {
        let shortcuts = Shortcuts(defaults: MemoryPreferences())
        XCTAssertNil(shortcuts.duplicate(of: .captureRegion))
        shortcuts.change(.recordDisplay, to: shortcuts.shortcut(.captureRegion))
        XCTAssertEqual(shortcuts.duplicate(of: .captureRegion), .recordDisplay)
        XCTAssertEqual(shortcuts.duplicate(of: .recordDisplay), .captureRegion)
    }
}

final class CropTests: XCTestCase {
    func testReversedDragInLetterboxAndKeyboardBounds() throws {
        var region = CropRegion(image: try solidImage(width: 200, height: 100))
        let canvas = CGSize(width: 400, height: 400)
        XCTAssertEqual(region.fitted(in: canvas), CGRect(x: 0, y: 100, width: 400, height: 200))
        region.select(from: CGPoint(x: 300, y: 200), to: CGPoint(x: 100, y: 50), in: canvas)
        XCTAssertEqual(region.rect, CGRect(x: 50, y: 0, width: 100, height: 50))
        region.adjust(dx: 500, dy: 500, resize: false)
        XCTAssertEqual(region.rect, CGRect(x: 100, y: 50, width: 100, height: 50))
        region.adjust(dx: -200, dy: -200, resize: true)
        XCTAssertEqual(region.rect.size, CGSize(width: 1, height: 1))
        region.select(from: .zero, to: .zero, in: .zero)
        XCTAssertEqual(region.rect.width, 1)
    }

    @MainActor
    func testOnlySelectedPixelsReachPasteboardAndSourceSurvives() async throws {
        let context = try XCTUnwrap(CGContext(data: nil, width: 64, height: 48, bitsPerComponent: 8, bytesPerRow: 0,
                                              space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 64, height: 48))
        context.setFillColor(red: 0, green: 1, blue: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 24, width: 32, height: 24))
        let folder = try TestFolder.make()
        defer { try? FileManager.default.removeItem(at: folder) }
        let media = try await MediaStore().saveImage(try XCTUnwrap(context.makeImage()), in: folder, format: .png,
                                                    naming: FileNaming(), target: .region)
        let original = try Data(contentsOf: media.url)
        let image = try await ImageFile.load(media.url)
        var region = CropRegion(image: image)
        region.select(from: .zero, to: CGPoint(x: 32, y: 24), in: region.size)
        let board = NSPasteboard(name: .init("SnapShadows.tests.\(UUID().uuidString)"))
        defer { board.releaseGlobally() }
        let export = CropExport(image: image, region: region)
        try await export.copy(to: board)
        XCTAssertNil(board.data(forType: .fileURL))
        let png = try XCTUnwrap(board.data(forType: .png))
        let output = try XCTUnwrap(NSBitmapImageRep(data: png))
        XCTAssertEqual(output.pixelsWide, 32)
        XCTAssertEqual(output.pixelsHigh, 24)
        for y in 0..<24 {
            for x in 0..<32 {
                let color = try XCTUnwrap(output.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB))
                XCTAssertGreaterThan(color.greenComponent, 0.95)
                XCTAssertLessThan(color.redComponent, 0.05)
            }
        }
        XCTAssertEqual(try Data(contentsOf: media.url), original)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), [media.name])
        let cancelled = Task { try await export.copy(to: board) }
        cancelled.cancel()
        let previous = board.changeCount
        do { try await cancelled.value; XCTFail("Expected cancellation") } catch is CancellationError {}
        XCTAssertEqual(board.changeCount, previous)
    }

    func testRepeatedCropEncoding() async throws {
        let image = try solidImage(width: 1600, height: 1000)
        let export = CropExport(image: image, region: CropRegion(image: image))
        let start = ContinuousClock.now
        for _ in 0..<20 {
            let png = try await export.png()
            XCTAssertFalse(png.isEmpty)
        }
        print("20 synthetic 800 × 500 PNG crops took \(start.duration(to: .now))")
    }
}

final class CaptureIntegrityTests: XCTestCase {
    func testUnicodeCollisionsPublishWithoutStrandingPartials() async throws {
        let folder = try TestFolder.make()
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = MediaStore()
        let image = try solidImage()
        let family = "👨‍👩‍👧‍👦"
        let naming = FileNaming(String(repeating: family, count: 180))
        let expected = String(repeating: family, count: 8)
        for i in 1...12 {
            let saved = try await store.saveImage(image, in: folder, naming: naming)
            XCTAssertEqual(saved.name, expected + (i == 1 ? "" : " (\(i))") + ".png")
        }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path).count, 12)
        XCTAssertTrue(MediaStore.unfinishedFiles(in: folder).isEmpty)
        let tricky = FileNaming("a/\u{301}b:\u{301}c\u{0}\n").baseName(mode: .screenshot, target: nil, date: Date())
        XCTAssertFalse(tricky.unicodeScalars.contains { "/:\0\n".unicodeScalars.contains($0) })
    }

    @MainActor
    func testLateClipboardCommitRespectsNewerCopiesAndCancellation() async throws {
        let board = NSPasteboard(name: .init("SnapShadows.tests.\(UUID().uuidString)"))
        defer { board.releaseGlobally() }
        func item(_ text: String) -> NSPasteboardItem {
            let value = NSPasteboardItem()
            value.setString(text, forType: .string)
            return value
        }
        for index in 0..<100 {
            let value = "New \(index)"
            do {
                try await ClipboardWrite.perform(on: board) {
                    if index.isMultiple(of: 2) {
                        board.clearContents()
                        board.setString(value, forType: .string)
                    } else {
                        try await ClipboardWrite.perform(on: board) { item(value) }
                    }
                    return item("Stale")
                }
                XCTFail("A stale request committed")
            } catch is CancellationError {}
            XCTAssertEqual(board.string(forType: .string), value)
        }
    }
}

final class PreviewWorkflowTests: XCTestCase {
    func testCropMovesResizesFlipsAndRedrawsWithoutDrift() throws {
        let region = CropRegion(image: try solidImage(width: 200, height: 100))
        let canvas = CGSize(width: 400, height: 400)
        XCTAssertEqual(region.box(in: canvas), CGRect(x: 100, y: 150, width: 200, height: 100))
        let moved = region.dragging(from: CGPoint(x: 200, y: 200), to: CGPoint(x: 999, y: 0), in: canvas)
        XCTAssertEqual(moved.rect, CGRect(x: 100, y: 0, width: 100, height: 50))
        let resized = region.dragging(from: CGPoint(x: 100, y: 150), to: CGPoint(x: 60, y: 120), in: canvas)
        XCTAssertEqual(resized.rect, CGRect(x: 30, y: 10, width: 120, height: 65))
        let flipped = region.dragging(from: CGPoint(x: 300, y: 200), to: CGPoint(x: 80, y: 210), in: canvas)
        XCTAssertEqual(flipped.rect, CGRect(x: 40, y: 25, width: 10, height: 50))
        let drawn = region.dragging(from: CGPoint(x: 40, y: 120), to: CGPoint(x: 240, y: 310), in: canvas)
        XCTAssertEqual(drawn.rect, CGRect(x: 20, y: 10, width: 100, height: 90))
        for handle in SelectionGeometry.Handle.allCases {
            let point = handle.anchor(in: region.box(in: canvas))
            XCTAssertEqual(region.dragging(from: point, to: point, in: canvas), region)
        }
    }

    func testRepeatedCropSavesRemainDistinctAndReadable() async throws {
        let folder = try TestFolder.make()
        defer { try? FileManager.default.removeItem(at: folder) }
        let image = try solidImage(width: 1600, height: 1000)
        let crop = CropExport(image: image, region: CropRegion(image: image))
        var urls = Set<URL>()
        for _ in 0..<20 {
            let saved = try await crop.save(in: folder)
            let loaded = try await MediaInfo.load(saved.url)
            XCTAssertEqual(loaded.pixels, PixelSize(width: 800, height: 500))
            XCTAssertTrue(urls.insert(saved.url).inserted)
            XCTAssertTrue(CaptureTag.isMarked(saved.url))
        }
        XCTAssertEqual(MediaStore.history(in: folder, limit: 30).recent.count, 20)
        XCTAssertTrue(MediaStore.unfinishedFiles(in: folder).isEmpty)
        do {
            _ = try await crop.save(in: folder.appendingPathComponent("absent"))
            XCTFail("Must not silently save to a fallback location")
        } catch { XCTAssertEqual(error as? CaptureIssue, .notWritable) }
    }

    @MainActor
    func testMalformedFolderAndOldHistoryDoNotLeakIntoNewFolder() throws {
        let store = MemoryPreferences()
        store.set(Data(#"{"folder":"https://example.invalid/path","delay":3}"#.utf8), forKey: "capturePreferences.v1")
        let model = AppModel(defaults: store)
        XCTAssertNil(model.preferences.values.folder)
        XCTAssertEqual(model.preferences.values.delay, .three)
        let folder = try TestFolder.make()
        defer { try? FileManager.default.removeItem(at: folder) }
        model.refreshHistory()
        model.recent = [folder.appendingPathComponent("old.png")]
        model.unfinished = [folder.appendingPathComponent("old.partial.mov")]
        model.preferences.values.folder = folder
        model.refreshHistory()
        XCTAssertTrue(model.recent.isEmpty)
        XCTAssertTrue(model.unfinished.isEmpty)
    }

    func testRejectsInvalidRecentFiles() async throws {
        let folder = try TestFolder.make()
        defer { try? FileManager.default.removeItem(at: folder) }
        let bad = folder.appendingPathComponent("broken.png")
        try Data("not an image".utf8).write(to: bad)
        for url in [folder, bad, try XCTUnwrap(URL(string: "https://example.invalid/file.png"))] {
            do { _ = try await MediaInfo.load(url); XCTFail("Invalid file accepted") }
            catch { XCTAssertTrue(error is CocoaError) }
        }
    }

    /// R2-D1 (closes R1 D10): The XCTest host must isolate AppModel from UserDefaults.standard.
    @MainActor
    func testTestHostUsesIsolatedPreferencesWithoutTouchingStandardDefaults() {
        XCTAssertTrue(AppDelegate.isTesting)
        let modelA = AppDelegate.makeModel(testing: true)
        let modelB = AppDelegate.makeModel(testing: true)
        modelA.preferences.values.delay = .ten
        XCTAssertEqual(modelB.preferences.values.delay, .none, "Isolated test models must not share persistent defaults")
    }

    /// R2-D2 (closes R1 D11): Rapid double-clicks on Save or Move to Trash must not race on the same URL.
    @MainActor
    func testFileOperationGatePreventsConcurrentSaveOrTrashOnSameURL() {
        var gate = FileOperationGate()
        let urlA = URL(fileURLWithPath: "/tmp/shot-a.png")
        let urlB = URL(fileURLWithPath: "/tmp/shot-b.png")
        XCTAssertTrue(gate.begin(urlA))
        XCTAssertFalse(gate.begin(urlA), "Duplicate in-flight operation on same URL must be rejected")
        XCTAssertTrue(gate.begin(urlB), "Different URLs may proceed concurrently")
        gate.end(urlA)
        XCTAssertTrue(gate.begin(urlA), "URL becomes available again after completion")
        gate.end(urlA)
        gate.end(urlB)
    }

    /// R2-D6: Adopting a symlink must be rejected and staged-looking basenames must be sanitized.
    @MainActor
    func testAdoptRejectsSymlinksAndSanitizesStagedNames() async throws {
        let folder = try TestFolder.make()
        let dest = try TestFolder.make()
        defer {
            try? FileManager.default.removeItem(at: folder)
            try? FileManager.default.removeItem(at: dest)
        }
        let targetFile = folder.appendingPathComponent("real.png")
        try Data("png".utf8).write(to: targetFile)
        let link = folder.appendingPathComponent("link.png")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: targetFile)

        let fakeMedia = CapturedMedia(url: link, pixels: PixelSize(width: 10, height: 10), byteCount: 3, movie: nil)
        do {
            _ = try await MediaStore().adopt(fakeMedia, into: dest)
            XCTFail("Symlink source must be rejected by adopt")
        } catch {
            XCTAssertEqual(error as? CaptureIssue, .notWritable)
        }

        // A source named with the staged prefix must be sanitized to a normal screenshot name.
        let stagedNamed = folder.appendingPathComponent("SnapShadows-spoof.png")
        try Data("png".utf8).write(to: stagedNamed)
        let stagedMedia = CapturedMedia(url: stagedNamed, pixels: PixelSize(width: 10, height: 10), byteCount: 3, movie: nil)
        let adopted = try await MediaStore().adopt(stagedMedia, into: dest)
        XCTAssertFalse(adopted.name.hasPrefix(StagedFile.prefix))
        XCTAssertTrue(FileManager.default.fileExists(atPath: adopted.url.path))
    }
}
