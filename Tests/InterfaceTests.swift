import ApplicationServices
import SwiftUI
import XCTest
@testable import SnapShadows

/// Exercise the actual SwiftUI surfaces in a host window. Snapshots contain only
/// this app's views, without any screen recording permissions or desktop pixels.
/// Set `TEST_RUNNER_SNAP_RENDER_DIR=/some/folder` to also write the PNGs to disk.
final class InterfaceTests: XCTestCase {
    func testPanelRejectsDelayedEventsAndRetiredMonitors() {
        let first = PanelOpening(start: 1)
        let second = PanelOpening(start: 2)
        XCTAssertFalse(first.accepts(3, current: second))
        XCTAssertFalse(second.accepts(1.99, current: second))
        XCTAssertFalse(second.accepts(3, current: nil))
        XCTAssertTrue(second.accepts(2.01, current: second))
        XCTAssertTrue(second.accepts(0, current: second))
    }

    @MainActor
    func testPanelClampsToBothEdgesOfSecondaryScreen() {
        let visible = NSRect(x: -1440, y: 120, width: 1440, height: 850)
        for x in [-1440, -720, -26] {
            let anchor = NSRect(x: x, y: 970, width: 26, height: 24)
            let frame = StatusController.panelFrame(anchor: anchor, size: NSSize(width: 358, height: 430),
                                                    visible: visible)
            XCTAssertTrue(visible.contains(frame))
            XCTAssertEqual(frame.maxY, anchor.minY - 6)
        }
    }

    private static let themes: [(String, NSAppearance.Name, ColorScheme)] = [
        ("light", .aqua, .light), ("dark", .darkAqua, .dark),
        ("light-contrast", .accessibilityHighContrastAqua, .light),
        ("dark-contrast", .accessibilityHighContrastDarkAqua, .dark)
    ]

    @MainActor
    func testStorageAdvisoryOnlyForRecordingWithLowKnownCapacity() async throws {
        let model = AppModel(defaults: MemoryPreferences())
        model.mode = .recording
        XCTAssertNil(model.recordingStorageWarning)
        model.startupFreeBytes = 12 << 30
        XCTAssertNil(model.recordingStorageWarning)
        model.startupFreeBytes = 10 << 30
        XCTAssertTrue(model.recordingStorageWarning?.contains("Startup disk") == true)
        for (suffix, appearance, theme) in Self.themes {
            let size = try await render(CapturePopover(model: model), appearance: appearance, theme: theme,
                                        name: "recording-storage-\(suffix).png")
            XCTAssertEqual(size.width, 358, accuracy: 1)
            XCTAssertLessThan(size.height, 720)
        }
        model.mode = .screenshot
        XCTAssertNil(model.recordingStorageWarning)
    }

    @MainActor
    func testMenuAndSettingsInAllAppearances() async throws {
        let folder = try TestFolder.make()
        defer { try? FileManager.default.removeItem(at: folder) }
        let model = AppModel(defaults: MemoryPreferences())
        for (suffix, appearance, theme) in Self.themes {
            for mode in CaptureMode.allCases {
                model.mode = mode
                let size = try await render(CapturePopover(model: model), appearance: appearance, theme: theme,
                                            name: "popover-\(mode.rawValue)-\(suffix).png")
                XCTAssertEqual(size.width, 358, accuracy: 1)
                XCTAssertGreaterThan(size.height, 260)
                XCTAssertLessThan(size.height, 640)
            }
            for section in SettingsSection.allCases {
                model.settingsSection = section
                let size = try await render(SettingsView(model: model), appearance: appearance, theme: theme,
                                            name: "settings-\(section.id)-\(suffix).png")
                XCTAssertEqual(size, SettingsView.size)
            }
        }

        // Popover with an interrupted-session notice and recent captures.
        let recent = (1...3).map { folder.appendingPathComponent("Screenshot 2026-12-15 at 0\($0).00.00.png") }
        model.recent = recent
        model.unfinished = [folder.appendingPathComponent("SnapShadows-\(UUID().uuidString).partial.mov")]
        model.mode = .screenshot
        for (suffix, appearance, theme) in Self.themes.prefix(2) {
            let size = try await render(CapturePopover(model: model), appearance: appearance, theme: theme,
                                        name: "popover-history-\(suffix).png")
            XCTAssertLessThan(size.height, 760)
        }
    }

    @MainActor
    func testLongDestinationsAndClipboardOnly() async throws {
        let model = AppModel(defaults: MemoryPreferences())
        model.preferences.values.folder = URL(fileURLWithPath: "/Example/Client delivery and approved screenshots")
        model.preferences.values.delay = .ten
        for action in [AfterCapture.saveAndCopy, .copyOnly] {
            model.preferences.values.afterCapture = action
            let size = try await render(CapturePopover(model: model), appearance: .darkAqua, theme: .dark,
                                        name: "destination-\(action.rawValue).png")
            XCTAssertEqual(size.width, 358, accuracy: 1)
            XCTAssertLessThan(size.height, 420)
        }
    }

    @MainActor
    func testQuickPreviewCardInAllAppearances() async throws {
        let folder = try TestFolder.make()
        defer { try? FileManager.default.removeItem(at: folder) }
        let model = AppModel(defaults: MemoryPreferences())
        let context = try XCTUnwrap(CGContext(data: nil, width: 1600, height: 1000, bitsPerComponent: 8, bytesPerRow: 0,
                                              space: CGColorSpaceCreateDeviceRGB(),
                                              bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(NSColor.systemTeal.cgColor)
        context.fill(CGRect(x: 0, y: 0, width: 1600, height: 1000))
        context.setFillColor(NSColor.systemOrange.cgColor)
        context.fillEllipse(in: CGRect(x: 500, y: 250, width: 600, height: 500))
        let media = try await MediaStore().saveImage(try XCTUnwrap(context.makeImage()), in: folder, format: .png,
                                                     naming: FileNaming(), target: .region)
        let state = QuickPreviewState()
        state.media = media
        state.copied = true
        for (suffix, appearance, theme) in Self.themes {
            let card = QuickPreviewCard(state: state, model: model, media: media, close: {}).padding(8)
            let size = try await render(card, appearance: appearance, theme: theme, name: "quick-preview-\(suffix).png",
                                        settle: .milliseconds(400))
            XCTAssertEqual(size.width, QuickPreviewCard.width + 16, accuracy: 1)
        }
        // The macOS 15 fallback (regular material). Offscreen capture can't draw Liquid Glass
        // controls, so this render is the one to review for the button row.
        for (suffix, appearance, theme) in Self.themes {
            let card = QuickPreviewCard(state: state, model: model, media: media, close: {}).padding(8)
                .environment(\.prefersMaterialBackground, true)
            _ = try await render(card, appearance: appearance, theme: theme, name: "quick-preview-material-\(suffix).png")
        }
        for width in [578, 920] {
            let preview = MediaPreview(model: model, media: media, player: nil, copied: true)
                .frame(width: CGFloat(width), height: 420)
            let size = try await render(preview, appearance: .darkAqua, theme: .dark,
                                        name: "preview-width-\(width).png", settle: .milliseconds(300))
            XCTAssertEqual(size.width, CGFloat(width))
        }
        let region = CropRegion(image: try XCTUnwrap(context.makeImage()))
        for (suffix, appearance, theme) in Self.themes {
            let width: CGFloat = theme == .light ? 578 : 840
            let preview = MediaPreview(model: model, media: media, player: nil, copied: false, crop: region)
                .frame(width: width, height: 420)
            let size = try await render(preview, appearance: appearance, theme: theme,
                                        name: "crop-\(suffix).png", settle: .milliseconds(300))
            XCTAssertEqual(size.width, width)
        }
        state.confirmingDelete = true
        _ = try await render(QuickPreviewCard(state: state, model: model, media: media, close: {}).padding(8),
                             appearance: .aqua, theme: .light, name: "quick-preview-delete-light.png")
    }

    /// Every button a VoiceOver user reaches must announce what it does.
    @MainActor
    func testKeyControlsHaveAccessibilityLabels() async throws {
        let model = AppModel(defaults: MemoryPreferences())
        model.recent = [URL(fileURLWithPath: "/tmp/Screenshot 2026-12-15 at 01.00.00.png")]
        model.unfinished = [URL(fileURLWithPath: "/tmp/SnapShadows-\(UUID().uuidString).partial.mov")]
        let view = NSHostingView(rootView: CapturePopover(model: model))
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: view.fittingSize), styleMask: .borderless,
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = view
        defer { window.close() }
        window.orderFrontRegardless()
        window.layoutIfNeeded()
        window.display()
        try await Task.sleep(for: .milliseconds(300))

        // Query this process through the Accessibility API, as VoiceOver does. The SwiftUI
        // tree is only built for an assistive client, so walk it off the main thread.
        let pid = getpid()
        let (labels, unlabeledButtons) = await Task.detached { () -> ([String], Int) in
            var labels: [String] = []
            var unlabeled = 0
            func text(_ element: AXUIElement, _ attribute: String) -> String? {
                var value: CFTypeRef?
                guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
                      let string = value as? String, !string.isEmpty else { return nil }
                return string
            }
            func walk(_ element: AXUIElement, _ depth: Int) {
                guard depth < 40 else { return }
                let label = text(element, kAXTitleAttribute) ?? text(element, kAXDescriptionAttribute)
                if let label { labels.append(label) }
                let role = text(element, kAXRoleAttribute)
                if [kAXButtonRole, kAXMenuButtonRole, kAXPopUpButtonRole].contains(role ?? ""), label == nil {
                    unlabeled += 1
                }
                var children: CFTypeRef?
                if AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &children) == .success,
                   let list = children as? [AXUIElement] { list.forEach { walk($0, depth + 1) } }
            }
            walk(AXUIElementCreateApplication(pid), 0)
            return (labels, unlabeled)
        }.value
        XCTAssertEqual(unlabeledButtons, 0, "Buttons without a label")
        for expected in ["Settings", "More options", "Capture Region", "Capture Window", "Capture Display",
                         "Recover", "Show unfinished files in Finder"] {
            XCTAssertTrue(labels.contains { $0.contains(expected) }, "Missing \(expected) in \(labels)")
        }
        XCTAssertTrue(labels.contains { $0.contains("Open Screenshot 2026-12-15") }, "Recent captures unlabeled")
    }

    @MainActor
    private func render<Content: View>(_ content: Content, appearance name: NSAppearance.Name, theme: ColorScheme,
                                       name file: String, settle: Duration = .milliseconds(100)) async throws -> CGSize {
        let appearance = try XCTUnwrap(NSAppearance(named: name))
        let view = NSHostingView(rootView: content
            .environment(\.colorScheme, theme)
            .environment(\.controlActiveState, .key)
            .background(Color(nsColor: .windowBackgroundColor)))
        view.appearance = appearance
        let size = view.fittingSize
        let rect = CGRect(origin: .zero, size: size)
        let host = NSWindow(contentRect: rect, styleMask: .borderless, backing: .buffered, defer: false)
        host.appearance = appearance
        host.isReleasedWhenClosed = false
        host.contentView = view
        defer { host.close() }
        view.frame = rect
        host.layoutIfNeeded()
        host.display()
        try await Task.sleep(for: settle)
        view.layoutSubtreeIfNeeded()
        let rep = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes: nil,
                                                  pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2),
                                                  bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                                  colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        rep.size = size
        view.cacheDisplay(in: rect, to: rep)
        let png = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
        XCTAssertGreaterThan(png.count, 5000)
        let attachment = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
        attachment.name = file
        attachment.lifetime = .keepAlways
        add(attachment)
        return size
    }
}
