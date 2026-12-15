import SwiftUI
import XCTest
@testable import SnapShadows

/// Exercise the actual SwiftUI surfaces in a host window. Snapshots contain only
/// this app's views, without any screen recording permissions or desktop pixels.
final class InterfaceTests: XCTestCase {
    @MainActor
    func testMenuAndSettingsInBothAppearances() async throws {
        let model = AppModel(defaults: MemoryPreferences())
        for theme in [ColorScheme.light, .dark] {
            let suffix = theme == .light ? "light" : "dark"
            for mode in CaptureMode.allCases {
                model.mode = mode
                let size = try await render(CapturePopover(model: model), theme: theme,
                                            name: "\(mode.rawValue)-\(suffix).png")
                XCTAssertEqual(size.width, 358, accuracy: 1)
                XCTAssertGreaterThan(size.height, 260)
                XCTAssertLessThan(size.height, 560)
            }
            for section in SettingsSection.allCases {
                model.settingsSection = section
                let size = try await render(SettingsView(model: model), theme: theme,
                                            name: "\(section.id)-settings-\(suffix).png")
                XCTAssertEqual(size, CGSize(width: 548, height: 418))
            }
        }
    }

    @MainActor
    private func render<Content: View>(_ content: Content, theme: ColorScheme, name: String) async throws -> CGSize {
        let appearance = try XCTUnwrap(NSAppearance(named: theme == .light ? .aqua : .darkAqua))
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
        try await Task.sleep(for: .milliseconds(100))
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
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        return size
    }
}
