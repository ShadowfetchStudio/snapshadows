import SwiftUI

@MainActor
final class StatusController: NSObject {
    private let model: AppModel
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    private let hosting: NSHostingController<CapturePopover>
    private let countdown = Countdown()
    private var confirmation: Task<Void, Never>?

    init(model: AppModel) {
        self.model = model
        hosting = NSHostingController(rootView: CapturePopover(model: model))
        super.init()
        item.button?.target = self
        item.button?.action = #selector(toggle(_:))
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        item.button?.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        popover.contentViewController = hosting
        popover.behavior = .transient
        // An animated close can still report isShown on the next menu bar press.
        // Keep the status button responsive to rapid open / close / reopen.
        popover.animates = false
        update()
    }

    func show() {
        guard let button = item.button else { return }
        model.refresh()
        NSApp.activate()
        popover.contentSize = hosting.view.fittingSize
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    @objc private func toggle(_ sender: NSStatusBarButton) {
        if NSApp.currentEvent?.type == .rightMouseUp, model.capture.canStop {
            model.capture.stop()
        } else if popover.isShown {
            dismiss()
        } else {
            show()
        }
    }

    func dismiss() {
        if popover.isShown { popover.performClose(nil) }
    }

    func hideCaptureUI() {
        countdown.hide()
        dismiss()
    }

    func update() {
        guard let button = item.button else { return }
        confirmation?.cancel()
        confirmation = nil
        let phase = model.capture.phase
        if case .countdown = phase {
            countdown.show(capture: model.capture)
        } else {
            countdown.hide()
        }
        button.contentTintColor = nil
        button.title = ""
        button.imagePosition = .imageOnly
        button.image = Self.image(for: phase)
        button.appearsDisabled = false
        var tooltip = "SnapShadows"
        switch phase {
        case .recording:
            button.contentTintColor = .systemRed
            button.imagePosition = .imageLeading
            button.title = " " + model.capture.progress.clock
            tooltip = "Recording \(model.capture.progress.clock). Click for options, right-click to stop."
        case .countdown(let remaining):
            button.imagePosition = .imageLeading
            button.title = " \(remaining)"
            tooltip = phase.label
        case .preparing, .selecting, .saving, .starting, .finalizing:
            // Dimmed while busy, so the item reads as "working" without a spinner in the menu bar.
            button.appearsDisabled = phase != .finalizing
            tooltip = phase.label
        case .idle:
            if let label = model.shortcuts.label(.captureRegion) { tooltip = "SnapShadows · Region \(label)" }
        }
        button.toolTip = tooltip
        button.setAccessibilityLabel(tooltip)
        if popover.isShown { popover.contentSize = hosting.view.fittingSize }
    }

    func confirm(_ title: String) { feedback(title, symbol: "checkmark.circle.fill") }

    func inform(_ title: String) { feedback(title, symbol: "info.circle") }

    private func feedback(_ title: String, symbol: String) {
        guard model.capture.isIdle else { return }
        confirmation?.cancel()
        item.button?.image = NSImage(systemSymbolName: symbol, accessibilityDescription: title)
        item.button?.toolTip = title
        item.button?.setAccessibilityLabel(title)
        confirmation = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            self?.update()
        }
    }

    /// SF Symbols keep the status item consistent with the system menu bar at every size,
    /// in light, dark and Increase Contrast. Red is reserved for an active recording.
    static func symbol(for phase: CapturePhase) -> (name: String, description: String) {
        switch phase {
        case .idle: ("camera.viewfinder", "SnapShadows")
        case .recording: ("record.circle", "Recording")
        case .countdown: ("timer", "Timer")
        case .finalizing: ("arrow.down.circle", "Saving recording")
        case .preparing, .selecting, .saving, .starting: ("camera.viewfinder", phase.label)
        }
    }

    private static func image(for phase: CapturePhase) -> NSImage? {
        let (name, description) = symbol(for: phase)
        let config = NSImage.SymbolConfiguration(pointSize: 15, weight: .regular)
        let image = NSImage(systemSymbolName: name, accessibilityDescription: description)?
            .withSymbolConfiguration(config)
        image?.isTemplate = true
        return image
    }
}
