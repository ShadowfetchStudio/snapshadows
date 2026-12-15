import SwiftUI

@MainActor
final class StatusController: NSObject {
    private let model: AppModel
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let popover = NSPopover()
    private let hosting: NSHostingController<CapturePopover>
    private let countdown = Countdown()
    private var confirmation: Task<Void, Never>?
    private var symbol = StatusController.menuSymbol()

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
        popover.animates = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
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
        var tooltip = "SnapShadows"
        switch phase {
        case .recording:
            button.image = NSImage(systemSymbolName: "stop.circle.fill", accessibilityDescription: "Recording")
            button.contentTintColor = .systemRed
            button.imagePosition = .imageLeading
            button.title = " " + model.capture.progress.clock
            tooltip = "Recording \(model.capture.progress.clock) · Right-click to stop"
        case .countdown(let remaining):
            button.image = NSImage(systemSymbolName: "timer", accessibilityDescription: "Timer")
            button.imagePosition = .imageLeading
            button.title = " \(remaining)"
            tooltip = phase.label
        case .preparing, .selecting, .saving, .starting, .finalizing:
            button.image = NSImage(systemSymbolName: "ellipsis.circle", accessibilityDescription: phase.label)
            tooltip = phase.label
        case .idle: button.image = symbol
        }
        button.toolTip = tooltip
        button.setAccessibilityLabel(tooltip)
        if popover.isShown { popover.contentSize = hosting.view.fittingSize }
    }

    func confirm(_ title: String) {
        guard model.capture.isIdle else { return }
        confirmation?.cancel()
        item.button?.image = NSImage(systemSymbolName: "checkmark.circle.fill", accessibilityDescription: title)
        item.button?.toolTip = title
        item.button?.setAccessibilityLabel(title)
        confirmation = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            self?.update()
        }
    }

    /// A one-color version of the SP mark remains readable in the system status area.
    private static func menuSymbol() -> NSImage {
        let image = NSImage(size: NSSize(width: 23, height: 18), flipped: false) { rect in
            let path = NSBezierPath()
            for x: CGFloat in [1.25, rect.width - 1.25] {
                for y: CGFloat in [1.25, rect.height - 1.25] {
                    let dx: CGFloat = x < rect.midX ? 1 : -1
                    let dy: CGFloat = y < rect.midY ? 1 : -1
                    path.move(to: CGPoint(x: x, y: y + dy * 4))
                    path.line(to: CGPoint(x: x, y: y + dy * 2))
                    path.curve(to: CGPoint(x: x + dx * 2, y: y),
                               controlPoint1: CGPoint(x: x, y: y + dy * 0.8),
                               controlPoint2: CGPoint(x: x + dx * 0.8, y: y))
                    path.line(to: CGPoint(x: x + dx * 4, y: y))
                }
            }
            NSColor.black.setStroke()
            path.lineWidth = 1.5
            path.lineCapStyle = .round
            path.stroke()
            let text = "SP" as NSString
            let style: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 10, weight: .bold),
                                                        .foregroundColor: NSColor.black]
            let size = text.size(withAttributes: style)
            text.draw(at: CGPoint(x: (rect.width - size.width) / 2, y: (rect.height - size.height) / 2),
                      withAttributes: style)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "SnapShadows"
        return image
    }
}
