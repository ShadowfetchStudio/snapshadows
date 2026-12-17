import SwiftUI

@MainActor
final class StatusController: NSObject {
    private let model: AppModel
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let panel = NSPanel(contentRect: .zero,
                                styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel],
                                backing: .buffered, defer: false)
    private let hosting: NSHostingController<CapturePopover>
    private var opening: PanelOpening?
    private var outsideClick: Any?
    private var localClick: Any?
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
        panel.title = "SnapShadows"
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovable = false
        panel.hidesOnDeactivate = false
        panel.level = .popUpMenu
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        panel.animationBehavior = .none
        panel.contentViewController = hosting
        update()
    }

    func show() {
        model.refresh()
        guard positionPanel() else { return }
        removeClickHandlers()
        let session = PanelOpening(start: ProcessInfo.processInfo.systemUptime)
        opening = session
        panel.makeKeyAndOrderFront(nil)
        // The panel stays open through activation changes. Ignore global event
        // details and listen only for outside mouse presses while it is visible.
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        outsideClick = NSEvent.addGlobalMonitorForEvents(matching: clicks) { [weak self] event in
            guard let self, session.accepts(event.timestamp, current: self.opening) else { return }
            self.dismiss()
        }
        localClick = NSEvent.addLocalMonitorForEvents(matching: clicks.union(.keyDown)) { [weak self] event in
            guard let self, session.accepts(event.timestamp, current: self.opening),
                  let panel = self.hosting.view.window else { return event }
            if event.type == .keyDown {
                if event.keyCode == 53 && event.window === panel {
                    if self.model.capture.phase.isCancellable { self.model.capture.cancel() }
                    else { self.dismiss() }
                    return nil
                }
            } else if event.window !== panel, event.window !== self.item.button?.window,
                      event.window?.parent !== panel {
                self.dismiss()
            }
            return event
        }
    }

    @discardableResult
    private func positionPanel() -> Bool {
        guard let button = item.button, let window = button.window, let screen = window.screen else { return false }
        let anchor = window.convertToScreen(button.convert(button.bounds, to: nil))
        let size = hosting.view.fittingSize
        panel.setFrame(Self.panelFrame(anchor: anchor, size: size, visible: screen.visibleFrame), display: true)
        return true
    }

    static func panelFrame(anchor: NSRect, size: NSSize, visible: NSRect) -> NSRect {
        let bounds = visible.insetBy(dx: 6, dy: 6)
        let x = min(max(bounds.minX, anchor.midX - size.width / 2), bounds.maxX - size.width)
        let top = min(bounds.maxY, anchor.minY - 6)
        return NSRect(x: x, y: max(bounds.minY, top - size.height), width: size.width, height: size.height)
    }

    private func removeClickHandlers() {
        opening = nil
        if let outsideClick { NSEvent.removeMonitor(outsideClick) }
        if let localClick { NSEvent.removeMonitor(localClick) }
        outsideClick = nil
        localClick = nil
    }

    @objc private func toggle(_ sender: NSStatusBarButton) {
        if NSApp.currentEvent?.type == .rightMouseUp, model.capture.canStop {
            model.capture.stop()
        } else if panel.isVisible {
            dismiss()
        } else {
            show()
        }
    }

    func dismiss() {
        removeClickHandlers()
        panel.orderOut(nil)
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
            if model.capture.progress.isStalled {
                button.title = " ! " + model.capture.progress.clock
                tooltip = "No recording progress reported for 12 seconds. Click to check or stop."
            }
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
        if panel.isVisible { positionPanel() }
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


/// The press that opened the panel can be delivered late. Never let a
/// callback from an earlier opening dismiss a newly shown panel.
final class PanelOpening {
    private let start: TimeInterval
    init(start: TimeInterval) { self.start = start }

    func accepts(_ timestamp: TimeInterval, current: PanelOpening?) -> Bool {
        self === current && (timestamp == 0 || timestamp >= start)
    }
}
