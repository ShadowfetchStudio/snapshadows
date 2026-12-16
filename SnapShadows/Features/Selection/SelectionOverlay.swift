import AppKit

struct DisplayChoice {
    let id: CGDirectDisplayID
    let region: DisplayRegion?
}

private final class ChooserPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// One panel per display keeps local coordinates unambiguous when scales differ.
@MainActor
final class SelectionOverlay: NSObject {
    private let mode: CaptureMode
    private let target: CaptureTarget
    private let captureOnRelease: Bool
    private var panels: [ChooserPanel] = []
    private var continuation: CheckedContinuation<DisplayChoice, Error>?
    private weak var current: SelectorCanvas?
    private var previousApp: NSRunningApplication?

    init(mode: CaptureMode, target: CaptureTarget, captureOnRelease: Bool = true) {
        self.mode = mode
        self.target = target
        self.captureOnRelease = captureOnRelease
    }

    func choose() async throws -> DisplayChoice {
        let screens = NSScreen.screens.filter { $0.displayID != nil }
        guard !screens.isEmpty else { throw CaptureIssue.targetLost }
        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            previousApp = NSWorkspace.shared.frontmostApplication
            NSApplication.shared.activate()
            NotificationCenter.default.addObserver(self, selector: #selector(displaysChanged),
                                                    name: NSApplication.didChangeScreenParametersNotification,
                                                    object: nil)
            for screen in screens {
                let panel = ChooserPanel(contentRect: screen.frame, styleMask: [.borderless],
                                         backing: .buffered, defer: false)
                panel.level = .screenSaver
                panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
                panel.isOpaque = false
                panel.backgroundColor = .clear
                panel.hasShadow = false
                panel.hidesOnDeactivate = false
                panel.isReleasedWhenClosed = false
                panel.acceptsMouseMovedEvents = true
                panel.animationBehavior = .none
                let canvas = SelectorCanvas(screen: screen, target: target, mode: mode,
                                            captureOnRelease: captureOnRelease)
                canvas.onCancel = { [weak self] in self?.cancel() }
                canvas.onAccept = { [weak self] choice in self?.complete(.success(choice)) }
                canvas.onFocus = { [weak self, weak canvas] in
                    if let canvas { self?.focus(canvas) }
                }
                canvas.onNextScreen = { [weak self] in self?.cycleScreen() }
                panel.contentView = canvas
                panel.setFrame(screen.frame, display: true)
                panels.append(panel)
                panel.orderFrontRegardless()
            }
            let screenUnderMouse = panels.first { $0.frame.contains(NSEvent.mouseLocation) }
            if let canvas = (screenUnderMouse ?? panels.first)?.contentView as? SelectorCanvas {
                focus(canvas)
            }
        }
    }

    private func focus(_ canvas: SelectorCanvas) {
        if current !== canvas {
            current?.resetSelection()
            current = canvas
        }
        canvas.window?.makeKey()
        canvas.window?.makeFirstResponder(canvas)
        for panel in panels { panel.contentView?.needsDisplay = true }
    }

    private func cycleScreen() {
        guard let current, let index = panels.firstIndex(where: { $0.contentView === current }),
              let canvas = panels[(index + 1) % panels.count].contentView as? SelectorCanvas else { return }
        focus(canvas)
    }

    @objc private func displaysChanged() { complete(.failure(CaptureIssue.targetLost)) }

    func cancel() { complete(.failure(CancellationError())) }

    private func complete(_ result: Result<DisplayChoice, Error>) {
        guard let continuation else { return }
        self.continuation = nil
        NotificationCenter.default.removeObserver(self)
        for panel in panels {
            panel.orderOut(nil)
            panel.close()
        }
        panels.removeAll()
        if let previousApp, previousApp.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            previousApp.activate(options: [])
        }
        self.previousApp = nil
        continuation.resume(with: result)
    }
}

/// Internal so tests can drive it with synthetic events. Only `SelectionOverlay` creates one in the app.
final class SelectorCanvas: NSView {
    var onAccept: ((DisplayChoice) -> Void)?
    var onCancel: (() -> Void)?
    var onFocus: (() -> Void)?
    var onNextScreen: (() -> Void)?

    private enum Drag {
        case draw(CGPoint)
        case move(CGPoint, CGRect)
        case resize(SelectionGeometry.Handle, CGRect)
    }

    private let screen: NSScreen
    private let target: CaptureTarget
    private let mode: CaptureMode
    private let captureOnRelease: Bool
    private var drag: Drag?
    /// Latched when Shift is down at any point of a drag, so letting go of Shift a moment
    /// before the mouse still keeps the outline for adjusting.
    private var holdingAdjust = false
    private var selection: CGRect? {
        didSet {
            needsDisplay = true
            guard let selection, let size = try? PixelSize(points: selection.size, scale: screen.backingScaleFactor) else {
                setAccessibilityValue(nil)
                return
            }
            setAccessibilityValue("\(size.width) by \(size.height) pixels")
            if drag == nil { NSAccessibility.post(element: self, notification: .valueChanged) }
        }
    }
    private var acceptRect = CGRect.zero
    private var cancelRect = CGRect.zero
    private var tracking: NSTrackingArea?

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    init(screen: NSScreen, target: CaptureTarget, mode: CaptureMode, captureOnRelease: Bool) {
        self.screen = screen
        self.target = target
        self.mode = mode
        self.captureOnRelease = captureOnRelease
        super.init(frame: CGRect(origin: .zero, size: screen.frame.size))
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("\(mode.verb) \(target.name) on \(screen.localizedName)")
        let drawing = capturesOnRelease
            ? "Drag to capture. Hold Shift while dragging to adjust the region first."
            : "Drag to select."
        setAccessibilityHelp(target == .region
            ? "\(drawing) Space selects a centered region. Arrows move, Option plus arrows resize. Return confirms. Escape cancels."
            : "Click this screen or press Return. Tab switches screens. Escape cancels.")
    }

    /// Screenshot regions capture when a drag ends; recordings always wait for confirmation.
    private var capturesOnRelease: Bool { captureOnRelease && mode == .screenshot && target == .region }

    required init?(coder: NSCoder) { nil }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: .zero, options: [.activeAlways, .inVisibleRect, .mouseMoved,
                                                       .mouseEnteredAndExited, .cursorUpdate],
                                   owner: self, userInfo: nil)
        addTrackingArea(area)
        tracking = area
    }

    override func cursorUpdate(with event: NSEvent) { updateCursor(event) }
    override func mouseMoved(with event: NSEvent) { updateCursor(event) }
    override func mouseEntered(with event: NSEvent) {
        if target == .display && NSEvent.pressedMouseButtons == 0 { onFocus?() }
        updateCursor(event)
    }

    private func updateCursor(_ event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if acceptRect.contains(point) || cancelRect.contains(point) || target == .display {
            NSCursor.pointingHand.set()
        } else if let selection, let handle = hitHandle(point, selection) {
            switch handle {
            case .left, .right: NSCursor.resizeLeftRight.set()
            case .top, .bottom: NSCursor.resizeUpDown.set()
            default: NSCursor.crosshair.set()
            }
        } else if selection?.contains(point) == true {
            NSCursor.openHand.set()
        } else {
            NSCursor.crosshair.set()
        }
    }

    func resetSelection() {
        drag = nil
        holdingAdjust = false
        selection = nil
        acceptRect = .zero
        cancelRect = .zero
    }

    private func hitHandle(_ p: CGPoint, _ rect: CGRect) -> SelectionGeometry.Handle? {
        SelectionGeometry.Handle.allCases.first { handle in
            let anchor = handle.anchor(in: rect)
            return abs(p.x - anchor.x) < 7 && abs(p.y - anchor.y) < 7
        }
    }

    override func mouseDown(with event: NSEvent) {
        onFocus?()
        let p = convert(event.locationInWindow, from: nil)
        if cancelRect.contains(p) { cancel(); return }
        if target == .display || acceptRect.contains(p) { accept(); return }
        if let selection, let handle = hitHandle(p, selection) {
            drag = .resize(handle, selection)
        } else if let selection, selection.contains(p) {
            if event.clickCount == 2 { accept(); return }
            drag = .move(p, selection)
            NSCursor.closedHand.set()
        } else {
            selection = nil
            drag = .draw(p)
            holdingAdjust = event.modifierFlags.contains(.shift)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        if event.modifierFlags.contains(.shift) { holdingAdjust = true }
        switch drag {
        case .draw(let start):
            selection = CGRect(x: start.x, y: start.y, width: p.x - start.x, height: p.y - start.y)
                .standardized.intersection(bounds)
        case let .move(start, original):
            selection = SelectionGeometry.moved(original, by: CGPoint(x: p.x - start.x, y: p.y - start.y),
                                                within: bounds)
        case let .resize(handle, original):
            selection = SelectionGeometry.resized(original, handle: handle, to: p, within: bounds)
        case nil: break
        }
    }

    override func flagsChanged(with event: NSEvent) {
        if case .draw = drag, event.modifierFlags.contains(.shift) { holdingAdjust = true }
        super.flagsChanged(with: event)
    }

    override func mouseUp(with event: NSEvent) {
        let gesture: SelectionRelease.Gesture? = switch drag {
        case .draw: .draw
        case .move: .move
        case .resize: .resize
        case nil: nil
        }
        let adjust = holdingAdjust || event.modifierFlags.contains(.shift)
        drag = nil
        holdingAdjust = false
        needsDisplay = true
        switch SelectionRelease.decide(gesture, selection: selection, mode: mode,
                                       captureOnRelease: capturesOnRelease, holdingAdjust: adjust) {
        case .capture:
            // Closes the overlay. If the region is rejected it beeps and the outline stays adjustable.
            accept()
            return
        case .discard:
            if selection != nil { selection = nil }
        case .adjust:
            break
        }
        updateCursor(event)
    }

    override func rightMouseDown(with event: NSEvent) { cancel() }
    override func cancelOperation(_ sender: Any?) { cancel() }

    /// Forget the drag first: a mouse-up that arrives after Escape must not report a capture.
    private func cancel() {
        resetSelection()
        onCancel?()
    }

    override func keyDown(with event: NSEvent) {
        let step: CGFloat = event.modifierFlags.contains(.shift) ? 10 : 1
        switch event.keyCode {
        case 53: cancel()
        case 36, 76: accept()
        case 48: onNextScreen?()
        case 49:
            if target == .display { accept(); return }
            drag = nil
            holdingAdjust = false
            selection = bounds.insetBy(dx: bounds.width / 4, dy: bounds.height / 4).integral
        case 123...126:
            guard let selection else { return }
            let dx: CGFloat = event.keyCode == 123 ? -step : event.keyCode == 124 ? step : 0
            let dy: CGFloat = event.keyCode == 125 ? -step : event.keyCode == 126 ? step : 0
            if event.modifierFlags.contains(.option) {
                let corner = CGPoint(x: max(selection.minX + 2, selection.maxX + dx),
                                     y: max(selection.minY + 2, selection.maxY + dy))
                self.selection = SelectionGeometry.resized(selection, handle: .topRight, to: corner, within: bounds)
            } else {
                self.selection = SelectionGeometry.moved(selection, by: CGPoint(x: dx, y: dy), within: bounds)
            }
        default: super.keyDown(with: event)
        }
    }

    private func accept() {
        drag = nil
        holdingAdjust = false
        guard let id = screen.displayID else { onCancel?(); return }
        if target == .display {
            onAccept?(DisplayChoice(id: id, region: nil))
        } else if let selection, SelectionRelease.isUsable(selection),
                  let region = try? DisplayRegion(displayID: id, screenFrame: screen.frame,
                                                  globalSelection: selection.offsetBy(dx: screen.frame.minX, dy: screen.frame.minY),
                                                  scale: screen.backingScaleFactor) {
            onAccept?(DisplayChoice(id: id, region: region))
        } else {
            NSSound.beep()
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let isDisplay = target == .display
        let active = window?.isKeyWindow == true
        let dim = NSBezierPath(rect: bounds)
        if let selection { dim.append(NSBezierPath(rect: selection)); dim.windingRule = .evenOdd }
        NSColor.black.withAlphaComponent(isDisplay && active ? 0.12 : 0.47).setFill()
        dim.fill()
        acceptRect = .zero
        cancelRect = .zero

        if isDisplay && active {
            NSColor.controlAccentColor.setStroke()
            let border = NSBezierPath(roundedRect: bounds.insetBy(dx: 3, dy: 3), xRadius: 12, yRadius: 12)
            border.lineWidth = 5
            border.stroke()
        }

        if let selection, !selection.isEmpty {
            drawOutline(selection)
            let pixels = try? PixelSize(points: selection.size, scale: screen.backingScaleFactor)
            let dimensions = (pixels?.description ?? "") + " px"
            let barWidth: CGFloat = drag == nil ? 336 : 152
            let x = min(max(12, selection.midX - barWidth / 2), bounds.width - barWidth - 12)
            let y = selection.minY >= 70 ? selection.minY - 58 : min(bounds.height - 70, selection.maxY + 14)
            let bar = CGRect(x: x, y: y, width: barWidth, height: 44)
            drawBar(bar)
            drawText(dimensions, in: CGRect(x: x, y: y, width: 152, height: 44), weight: .medium)
            if drag == nil {
                cancelRect = CGRect(x: x + 151, y: y + 6, width: 75, height: 32)
                acceptRect = CGRect(x: x + 230, y: y + 6, width: 100, height: 32)
                NSColor.white.withAlphaComponent(0.14).setFill()
                NSBezierPath(roundedRect: cancelRect, xRadius: 16, yRadius: 16).fill()
                drawText("Cancel", in: cancelRect, weight: .medium)
                NSColor.controlAccentColor.setFill()
                NSBezierPath(roundedRect: acceptRect, xRadius: 16, yRadius: 16).fill()
                drawText(mode.verb + "  ↩", in: acceptRect, weight: .semibold, color: .alternateSelectedControlTextColor)
            }
        } else {
            let title = isDisplay ? "Click to \(mode.verb.lowercased()) this display"
                : capturesOnRelease ? "Drag to capture a region" : "Drag to select a region"
            let hint = isDisplay ? "Tab switches displays"
                : capturesOnRelease ? "Hold Shift to adjust first" : "Space selects a centered area"
            let bar = CGRect(x: bounds.midX - 205, y: bounds.midY - 38, width: 410, height: 76)
            drawBar(bar)
            drawText(title, in: bar.offsetBy(dx: 0, dy: 11), weight: .semibold, size: 16)
            drawText(hint + "   ·   Esc cancels", in: bar.offsetBy(dx: 0, dy: -13),
                     size: 13, color: .white.withAlphaComponent(0.92))
        }
    }

    private func drawOutline(_ rect: CGRect) {
        NSColor.black.withAlphaComponent(0.5).setStroke()
        let outer = NSBezierPath(rect: rect.insetBy(dx: -1, dy: -1))
        outer.lineWidth = 3
        outer.stroke()
        NSColor.white.setStroke()
        let inner = NSBezierPath(rect: rect.insetBy(dx: -0.5, dy: -0.5))
        inner.lineWidth = 1.5
        inner.stroke()
        if drag == nil {
            for handle in SelectionGeometry.Handle.allCases {
                let p = handle.anchor(in: rect)
                let knob = NSBezierPath(ovalIn: CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8))
                NSColor.white.setFill()
                knob.fill()
                NSColor.black.withAlphaComponent(0.4).setStroke()
                knob.stroke()
            }
        }
    }

    private func drawBar(_ rect: CGRect) {
        let path = NSBezierPath(roundedRect: rect, xRadius: 19, yRadius: 19)
        let opacity: CGFloat = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency ? 1 : 0.92
        NSColor(white: 0.105, alpha: opacity).setFill()
        path.fill()
        let strong = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        NSColor.white.withAlphaComponent(strong ? 0.9 : 0.24).setStroke()
        path.stroke()
    }

    private func drawText(_ text: String, in box: CGRect, weight: NSFont.Weight = .regular,
                          size: CGFloat = 13, color: NSColor = .white) {
        let style: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: size, weight: weight),
                                                   .foregroundColor: color]
        let measured = (text as NSString).size(withAttributes: style)
        (text as NSString).draw(at: CGPoint(x: box.midX - measured.width / 2, y: box.midY - measured.height / 2),
                                withAttributes: style)
    }
}
