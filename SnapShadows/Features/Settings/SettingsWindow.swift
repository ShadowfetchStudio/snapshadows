import SwiftUI

@MainActor
final class SettingsWindow: NSObject, NSToolbarDelegate {
    private let model: AppModel
    private let window = NSWindow(contentRect: NSRect(origin: .zero, size: SettingsView.size),
                                  styleMask: [.titled, .closable, .miniaturizable],
                                  backing: .buffered, defer: false)
    private let toolbar = NSToolbar(identifier: "SnapShadows.Settings")

    init(model: AppModel) {
        self.model = model
        super.init()
        window.isReleasedWhenClosed = false
        window.title = "General"
        window.toolbarStyle = .preference
        toolbar.delegate = self
        toolbar.displayMode = .iconAndLabel
        toolbar.allowsUserCustomization = false
        window.toolbar = toolbar
        window.contentViewController = NSHostingController(rootView: SettingsView(model: model))
        window.center()
        window.setFrameAutosaveName("SnapShadows.Settings")
    }

    func open(_ section: SettingsSection) {
        select(section)
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func hide() { window.orderOut(nil) }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        SettingsSection.allCases.map { .init($0.id) }
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarAllowedItemIdentifiers(toolbar)
    }

    func toolbarSelectableItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarAllowedItemIdentifiers(toolbar)
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier itemIdentifier: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        guard let section = SettingsSection(rawValue: itemIdentifier.rawValue) else { return nil }
        let item = NSToolbarItem(itemIdentifier: itemIdentifier)
        item.image = NSImage(systemSymbolName: section.symbol, accessibilityDescription: section.name)
        item.label = section.name
        item.toolTip = switch section {
        case .general: "Choose where and how to save captures"
        case .recording: "Adjust video, pointer and audio settings"
        case .shortcuts: "Change keyboard shortcuts"
        case .privacy: "Check screen and microphone permissions"
        }
        item.target = self
        item.action = #selector(selected(_:))
        return item
    }

    @objc private func selected(_ item: NSToolbarItem) {
        if let section = SettingsSection(rawValue: item.itemIdentifier.rawValue) { select(section) }
    }

    private func select(_ section: SettingsSection) {
        model.settingsSection = section
        toolbar.selectedItemIdentifier = NSToolbarItem.Identifier(section.id)
        window.title = section.name
        model.refresh()
    }
}
