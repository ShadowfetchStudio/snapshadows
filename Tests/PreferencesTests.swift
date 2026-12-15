import AppKit
import XCTest
@testable import SnapShadows

@MainActor
final class MemoryPreferences: PreferenceStore {
    private var items: [String: Any] = [:]
    func data(forKey defaultName: String) -> Data? { items[defaultName] as? Data }
    func bool(forKey defaultName: String) -> Bool { items[defaultName] as? Bool ?? false }
    func set(_ value: Any?, forKey defaultName: String) { items[defaultName] = value }
}

final class PreferencesTests: XCTestCase {
    @MainActor
    func testAudioIsOptInAndSettingsPersist() {
        let memory = MemoryPreferences()
        let prefs = Preferences(defaults: memory)
        XCTAssertFalse(prefs.values.video.expectsAudio)
        XCTAssertEqual(prefs.values.afterCapture, .save)
        XCTAssertEqual(prefs.values.preview, .floating)
        XCTAssertEqual(prefs.values.video.preset, .fullHD)
        prefs.values.delay = .five
        prefs.values.video.systemAudio = true
        prefs.values.video.preset = .hd
        prefs.values.afterCapture = .saveAndCopy
        let snapshot = prefs.request(.recording, .window)
        XCTAssertEqual(prefs.values, Preferences(defaults: memory).values)
        prefs.values.video.microphone = true
        XCTAssertFalse(snapshot.video.microphone)
        XCTAssertTrue(snapshot.video.systemAudio)
        XCTAssertEqual(snapshot.delay, .five)
    }

    @MainActor
    func testConflictingShortcutsBecomeInactiveUntilResolved() {
        let memory = MemoryPreferences()
        let shortcuts = Shortcuts(defaults: memory)
        let window = shortcuts.shortcut(.captureWindow)
        shortcuts.change(.captureRegion, to: window)
        XCTAssertEqual(shortcuts.conflicts, [.captureRegion, .captureWindow])
        XCTAssertNil(shortcuts.label(.captureWindow))
        var disabled = window
        disabled.enabled = false
        shortcuts.change(.captureRegion, to: disabled)
        XCTAssertTrue(shortcuts.conflicts.isEmpty)
        XCTAssertEqual(shortcuts.label(.captureWindow), "⌥⇧3")
        XCTAssertNil(Shortcuts(defaults: memory).label(.captureRegion))
        shortcuts.reset()
        XCTAssertEqual(shortcuts.bindings, Shortcut.standard)
        XCTAssertEqual(Set(Shortcut.standard.values).count, ShortcutAction.allCases.count)
    }

    @MainActor
    func testKeyboardEventsRequireExactModifiersAndEnabledBindings() {
        let shortcuts = Shortcuts(defaults: MemoryPreferences())
        XCTAssertEqual(shortcuts.action(for: 19, flags: [.option, .shift, .capsLock]), .captureRegion)
        XCTAssertEqual(shortcuts.action(for: 29, flags: [.option, .shift]), .stop)
        XCTAssertNil(shortcuts.action(for: 19, flags: [.option]))
        XCTAssertNil(shortcuts.action(for: 19, flags: [.command, .option, .shift]))
        shortcuts.change(.captureWindow, to: shortcuts.shortcut(.captureRegion))
        XCTAssertNil(shortcuts.action(for: 19, flags: [.option, .shift]))
        shortcuts.change(.captureRegion, to: Shortcut(key: "A", enabled: false))
        XCTAssertEqual(shortcuts.action(for: 19, flags: [.option, .shift]), .captureWindow)
        XCTAssertNil(shortcuts.action(for: 0, flags: [.option, .shift]))
    }

    @MainActor
    func testPackagedAppMetadata() {
        let info = Bundle.main.infoDictionary
        XCTAssertEqual(info?["CFBundleIdentifier"] as? String, "studio.shadowfetch.snapshadows")
        XCTAssertEqual(info?["LSUIElement"] as? Bool, true)
        XCTAssertEqual(info?["CFBundleIconName"] as? String, "AppIcon")
        for key in ["NSMicrophoneUsageDescription", "NSAudioCaptureUsageDescription", "NSScreenCaptureUsageDescription"] {
            XCTAssertFalse((info?[key] as? String ?? "").isEmpty, key)
        }
    }

    @MainActor
    func testClipboardIsIsolatedAndMissingImagePreservesContents() async throws {
        let pasteboard = NSPasteboard(name: .init("SnapShadows.tests.\(UUID().uuidString)"))
        defer { pasteboard.releaseGlobally() }
        let folder = try TestFolder.make()
        defer { try? FileManager.default.removeItem(at: folder) }
        let imageURL = try XCTUnwrap(Bundle.main.url(forResource: "AppIcon", withExtension: "icns"))
        let icon = try XCTUnwrap(NSImage(contentsOf: imageURL))
        let data = try XCTUnwrap(icon.tiffRepresentation)
        let png = try XCTUnwrap(NSBitmapImageRep(data: data)?.representation(using: .png, properties: [:]))
        let url = folder.appendingPathComponent("test.png")
        try png.write(to: url)
        try await ImageFile.copy(url, to: pasteboard)
        XCTAssertEqual(pasteboard.data(forType: .png), png)
        let count = pasteboard.changeCount
        do {
            try await ImageFile.copy(folder.appendingPathComponent("missing.png"), to: pasteboard)
            XCTFail("Missing file copied")
        } catch {
            XCTAssertEqual(pasteboard.changeCount, count)
            XCTAssertEqual(pasteboard.data(forType: .png), png)
        }
    }

    @MainActor
    func testCaptureOnReleaseDefaultsOnPersistsAndReachesTheRequest() {
        let memory = MemoryPreferences()
        // Settings saved before this option existed keep everything else and turn it on.
        let older = #"{"delay":3,"format":"jpeg","afterCapture":"saveAndCopy","filenamePattern":"{date}"}"#
        memory.set(Data(older.utf8), forKey: "capturePreferences.v1")
        let prefs = Preferences(defaults: memory)
        XCTAssertTrue(prefs.values.captureOnRelease)
        XCTAssertEqual(prefs.values.delay, .three)
        XCTAssertEqual(prefs.values.format, .jpeg)
        XCTAssertEqual(prefs.values.afterCapture, .saveAndCopy)
        XCTAssertTrue(prefs.request(.screenshot, .region).captureOnRelease)

        prefs.values.captureOnRelease = false
        XCTAssertFalse(Preferences(defaults: memory).values.captureOnRelease)
        XCTAssertFalse(prefs.request(.screenshot, .region).captureOnRelease)
        XCTAssertTrue(Preferences(defaults: MemoryPreferences()).values.captureOnRelease)
    }
}
