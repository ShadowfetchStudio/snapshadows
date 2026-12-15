import SwiftUI

private final class TimerPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

@MainActor
final class Countdown {
    private var panel: TimerPanel?
    private var previousApp: NSRunningApplication?

    func show(capture: CaptureCoordinator) {
        guard panel == nil, let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) })
                ?? NSScreen.main else { return }
        let area = screen.visibleFrame
        let panel = TimerPanel(contentRect: CGRect(x: area.midX - 122, y: area.maxY - 88, width: 244, height: 56),
                               styleMask: .borderless, backing: .buffered, defer: false)
        self.panel = panel
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.level = .floating
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.contentViewController = NSHostingController(rootView: CountdownView(capture: capture))
        previousApp = NSWorkspace.shared.frontmostApplication
        NSApp.activate()
        panel.makeKeyAndOrderFront(nil)
    }

    func hide() {
        guard let panel else { return }
        panel.orderOut(nil)
        panel.close()
        self.panel = nil
        if NSApp.isActive, let previousApp, previousApp.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            previousApp.activate(options: [])
        }
        previousApp = nil
    }
}

private struct CountdownView: View {
    let capture: CaptureCoordinator
    @Environment(\.accessibilityReduceTransparency) private var opaque

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: capture.request?.mode.symbol ?? "timer")
                .font(.title3)
                .accessibilityHidden(true)
            Text(capture.phase.label).font(.headline).monospacedDigit()
            Spacer()
            Button("Cancel") { capture.cancel() }
                .keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, 14)
        .frame(width: 244, height: 56)
        .background(opaque ? AnyShapeStyle(Color(nsColor: .windowBackgroundColor)) : AnyShapeStyle(.regularMaterial),
                    in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}
