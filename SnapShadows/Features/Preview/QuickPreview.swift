import SwiftUI
import UniformTypeIdentifiers

private final class QuickPanel: NSPanel {
    // Buttons work without taking focus from the app the user is working in.
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    var onEscape: (() -> Void)?
    override func cancelOperation(_ sender: Any?) { onEscape?() }
}

/// A small floating review card after a capture: Copy, Save, Show in Finder, Delete.
/// It never steals focus, pauses its timeout while the pointer is over it, and follows
/// Reduce Motion by fading in place instead of sliding.
@MainActor
final class QuickPreview {
    static let size = CGSize(width: 292, height: 250)
    private var panel: QuickPanel?
    private var dismissal: Task<Void, Never>?
    private let state = QuickPreviewState()
    private(set) var media: CapturedMedia?

    var isShown: Bool { panel != nil }

    func show(_ media: CapturedMedia, model: AppModel, copied: Bool) {
        state.media = media
        state.copied = copied
        state.confirmingDelete = false
        state.hovering = false
        self.media = media
        if panel == nil { makePanel(model: model) }
        guard let panel else { return }
        let target = frame(fitting: panel.contentView?.fittingSize)
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        if panel.isVisible {
            panel.setFrame(target, display: true)
        } else if reduceMotion {
            panel.setFrame(target, display: false)
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.15
                panel.animator().alphaValue = 1
            }
        } else {
            panel.setFrame(target.offsetBy(dx: 32, dy: 0), display: false)
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.25
                context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().setFrame(target, display: true)
                panel.animator().alphaValue = 1
            }
        }
        scheduleDismissal()
    }

    /// Updates the card after Save moved a clipboard-only screenshot into the folder.
    func replace(_ old: URL, with media: CapturedMedia) {
        guard self.media?.url == old else { return }
        self.media = media
        state.media = media
        scheduleDismissal()
    }

    func close(animated: Bool = true) {
        dismissal?.cancel()
        dismissal = nil
        guard let panel else { return }
        self.panel = nil
        media = nil
        state.media = nil
        guard animated else {
            panel.orderOut(nil)
            panel.close()
            return
        }
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        NSAnimationContext.runAnimationGroup { context in
            context.duration = reduceMotion ? 0.12 : 0.2
            panel.animator().alphaValue = 0
            if !reduceMotion { panel.animator().setFrame(panel.frame.offsetBy(dx: 32, dy: 0), display: true) }
        } completionHandler: {
            MainActor.assumeIsolated {
                panel.orderOut(nil)
                panel.close()
            }
        }
    }

    private func makePanel(model: AppModel) {
        let panel = QuickPanel(contentRect: CGRect(origin: .zero, size: Self.size),
                               styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.animationBehavior = .none
        panel.setAccessibilityLabel("Capture preview")
        panel.onEscape = { [weak self] in self?.close() }
        let view = QuickPreviewView(state: state, model: model) { [weak self] in self?.close() } hover: { [weak self] inside in
            self?.state.hovering = inside
            self?.scheduleDismissal()
        }
        panel.contentViewController = NSHostingController(rootView: view)
        self.panel = panel
    }

    /// Bottom-right of the screen under the pointer, like the system screenshot thumbnail.
    private func frame(fitting: CGSize?) -> CGRect {
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        let area = screen?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1280, height: 800)
        let size = fitting.flatMap { $0.width > 0 && $0.height > 0 ? $0 : nil } ?? Self.size
        return CGRect(x: area.maxX - size.width - 12, y: area.minY + 12, width: size.width, height: size.height)
    }

    private func scheduleDismissal() {
        dismissal?.cancel()
        guard !state.hovering, !state.confirmingDelete else { return }
        dismissal = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(8)) } catch { return }
            self?.close()
        }
    }
}

@MainActor @Observable
final class QuickPreviewState {
    var media: CapturedMedia?
    var copied = false
    var confirmingDelete = false
    var hovering = false
}

struct QuickPreviewView: View {
    let state: QuickPreviewState
    let model: AppModel
    let close: () -> Void
    let hover: (Bool) -> Void

    var body: some View {
        if let media = state.media {
            QuickPreviewCard(state: state, model: model, media: media, close: close)
                .padding(8)
                .onHover(perform: hover)
        }
    }
}

struct QuickPreviewCard: View {
    static let width: CGFloat = 276
    @Bindable var state: QuickPreviewState
    let model: AppModel
    let media: CapturedMedia
    let close: () -> Void
    @State private var thumbnail: CGImage?
    @Environment(\.displayScale) private var scale

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topLeading) {
                Button { model.actions?.openPreview(media) } label: { preview }
                    .buttonStyle(.plain)
                    .help("Open in the preview window")
                    .accessibilityLabel(media.isImage ? "Open screenshot" : "Open recording")
                    .onDrag { NSItemProvider(contentsOf: media.url) ?? NSItemProvider() }
                Button(action: close) {
                    Image(systemName: "xmark.circle.fill")
                        .symbolRenderingMode(.hierarchical)
                        .font(.title3)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Close")
                .accessibilityLabel("Close preview")
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(media.name).font(.callout.weight(.medium)).lineLimit(1).truncationMode(.middle)
                Text(status).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            .accessibilityElement(children: .combine)
            if state.confirmingDelete {
                HStack(spacing: 8) {
                    Text("Move to Trash?").font(.callout)
                    Spacer(minLength: 0)
                    Button("Cancel") { state.confirmingDelete = false }
                        .keyboardShortcut(.cancelAction)
                    Button("Move to Trash", role: .destructive) {
                        state.confirmingDelete = false
                        model.actions?.trash(media)
                    }
                    .keyboardShortcut(.defaultAction)
                }
                .controlSize(.small)
            } else {
                actions
            }
        }
        .padding(10)
        .frame(width: Self.width)
        .modifier(FloatingCardBackground())
        .task(id: media.url) {
            thumbnail = media.isImage ? try? await ImageFile.load(media.url, maxPixels: 560) : nil
        }
    }

    private var preview: some View {
        ZStack {
            Color(nsColor: .underPageBackgroundColor)
            if let thumbnail {
                Image(decorative: thumbnail, scale: scale).resizable().scaledToFit()
            } else {
                Image(systemName: media.isImage ? "photo" : "film")
                    .font(.largeTitle)
                    .foregroundStyle(.secondary)
            }
            if let movie = media.movie {
                Text(RecordingStatus.timestamp(movie.duration))
                    .font(.caption.monospacedDigit())
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(.thinMaterial, in: Capsule())
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .padding(6)
            }
        }
        .frame(height: 136)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .contentShape(Rectangle())
    }

    private var actions: some View {
        HStack(spacing: 8) {
            if media.isImage {
                Button { model.actions?.copy(media) } label: { Label("Copy", systemImage: "doc.on.doc") }
                    .help("Copy the image to the clipboard")
            }
            if media.isSaved {
                Button { model.actions?.reveal(media) } label: { Label("Show in Finder", systemImage: "folder") }
                    .help("Show in Finder")
            } else {
                Button { model.actions?.save(media) } label: { Label("Save", systemImage: "square.and.arrow.down") }
                    .help("Save to \(model.preferences.folder.lastPathComponent)")
            }
            Spacer(minLength: 0)
            Button(role: .destructive) { state.confirmingDelete = true } label: {
                Label("Delete", systemImage: "trash")
            }
            .help("Move to Trash")
        }
        .labelStyle(.iconOnly)
        .controlSize(.regular)
        .buttonStyle(.bordered)
    }

    private var status: String {
        var parts = [media.pixels.description, media.sizeText]
        if let movie = media.movie { parts.append(movie.audioTracks > 0 ? "Audio" : "No audio") }
        if state.copied { parts.append(media.isSaved ? "Copied" : "On clipboard, not saved") }
        return parts.joined(separator: "  ·  ")
    }
}

extension EnvironmentValues {
    /// Forces the macOS 15 material background. Used by tests to render the fallback.
    @Entry var prefersMaterialBackground = false
}

/// Liquid Glass on macOS 26 and later; a regular material on macOS 15.
private struct FloatingCardBackground: ViewModifier {
    @Environment(\.prefersMaterialBackground) private var prefersMaterial

    func body(content: Content) -> some View {
        if #available(macOS 26, *), !prefersMaterial {
            content.glassEffect(.regular, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        } else {
            content
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.separator))
        }
    }
}
