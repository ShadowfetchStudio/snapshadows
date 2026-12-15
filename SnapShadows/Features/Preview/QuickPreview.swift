import AVFoundation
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
    private var state = QuickPreviewState()
    private(set) var media: CapturedMedia?

    var isShown: Bool { panel != nil }

    func show(_ media: CapturedMedia, model: AppModel, copied: Bool) {
        state.media = media
        state.copied = copied
        state.confirmingDelete = false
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
        state = QuickPreviewState()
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
        let view = QuickPreviewView(state: state, model: model) { [weak self] in self?.close() } interactionChanged: { [weak self, weak panel] in
            guard self?.panel === panel else { return }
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
        guard !state.hovering, !state.focused, !state.confirmingDelete else { return }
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
    var focused = false
}

struct QuickPreviewView: View {
    let state: QuickPreviewState
    let model: AppModel
    let close: () -> Void
    let interactionChanged: () -> Void
    @FocusState private var hasFocus: Bool

    var body: some View {
        if let media = state.media {
            QuickPreviewCard(state: state, model: model, media: media, close: close)
                .padding(8)
                .focused($hasFocus)
                .onHover { inside in
                    state.hovering = inside
                    interactionChanged()
                }
                .onChange(of: hasFocus) {
                    state.focused = hasFocus
                    interactionChanged()
                }
                .onChange(of: state.confirmingDelete) { interactionChanged() }
        }
    }
}

struct QuickPreviewCard: View {
    static let width: CGFloat = 276
    @Bindable var state: QuickPreviewState
    let model: AppModel
    let media: CapturedMedia
    let close: () -> Void
    @State private var thumbnail: (url: URL, image: CGImage)?
    @State private var hoveringPreview = false
    @Environment(\.displayScale) private var scale

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topLeading) {
                Button { model.actions?.openPreview(media) } label: { preview }
                    .buttonStyle(.plain)
                    .onHover { hoveringPreview = $0 }
                    .help("Click to open or drag the file to another app")
                    .accessibilityLabel(media.isImage ? "Open screenshot" : "Open recording")
                    .onDrag { NSItemProvider(contentsOf: media.url) ?? NSItemProvider() }
                Button(action: close) {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.bold))
                        .frame(width: 20, height: 20)
                        .background(.regularMaterial, in: Circle())
                        .overlay(Circle().strokeBorder(.separator))
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(2)
                .help("Close preview (Esc)")
                .accessibilityLabel("Close preview")
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(media.name).font(.body.weight(.medium)).lineLimit(1).truncationMode(.middle)
                    .help(media.name)
                Text(status).font(.caption.monospacedDigit()).foregroundStyle(.secondary).lineLimit(1)
                    .help(status)
            }
            .accessibilityElement(children: .combine)
            if state.confirmingDelete {
                HStack(spacing: 8) {
                    Image(systemName: "trash").foregroundStyle(.secondary).accessibilityHidden(true)
                    Spacer(minLength: 0)
                    Button("Move to Trash", role: .destructive) {
                        state.confirmingDelete = false
                        model.actions?.trash(media)
                    }
                    .help("Move this capture to the Trash")
                    Button("Cancel") { state.confirmingDelete = false }
                        .keyboardShortcut(.cancelAction)
                }
                .frame(minHeight: 26)
            } else {
                actions
            }
        }
        .padding(10)
        .frame(width: Self.width)
        .modifier(FloatingCardBackground())
        .task(id: media.url) {
            // Never show the preceding capture while a new thumbnail is decoding.
            let image: CGImage?
            if media.isImage {
                image = try? await ImageFile.load(media.url, maxPixels: 560)
            } else {
                let generator = AVAssetImageGenerator(asset: AVURLAsset(url: media.url))
                generator.appliesPreferredTrackTransform = true
                generator.maximumSize = CGSize(width: 560, height: 300)
                image = try? await generator.image(at: .zero).image
            }
            guard !Task.isCancelled else { return }
            thumbnail = image.map { (media.url, $0) }
        }
    }

    private var preview: some View {
        ZStack {
            Color(nsColor: .underPageBackgroundColor)
            if let thumbnail, thumbnail.url == media.url {
                Image(decorative: thumbnail.image, scale: scale).resizable().scaledToFit()
            } else if media.isImage {
                Image(systemName: "photo")
                    .font(.largeTitle)
                    .foregroundStyle(.secondary)
            }
            if let movie = media.movie {
                Image(systemName: "play.fill")
                    .font(.title3)
                    .frame(width: 36, height: 36)
                    .background(.regularMaterial, in: Circle())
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
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(hoveringPreview ? Color.accentColor : Color(nsColor: .separatorColor),
                              lineWidth: hoveringPreview ? 2 : 1)
                .allowsHitTesting(false)
        }
        .contentShape(Rectangle())
    }

    private var actions: some View {
        HStack(spacing: 8) {
            if media.isImage {
                Button { model.actions?.copy(media) } label: { Label("Copy", systemImage: "doc.on.doc") }
                    .help("Copy the image to the clipboard")
            }
            if media.isSaved {
                Button { model.actions?.reveal(media) } label: { Label("Finder", systemImage: "folder") }
                    .accessibilityLabel("Show in Finder")
                    .help("Show in Finder")
            } else {
                Button { model.actions?.save(media) } label: { Label("Save", systemImage: "square.and.arrow.down") }
                    .buttonStyle(.borderedProminent)
                    .help("Move the temporary file to \(model.preferences.folder.lastPathComponent)")
            }
            Spacer(minLength: 0)
            Button(role: .destructive) { state.confirmingDelete = true } label: {
                Label("Move to Trash", systemImage: "trash")
            }
            .labelStyle(.iconOnly)
            .help("Move to Trash")
        }
        .frame(minHeight: 26)
        .controlSize(.regular)
        .buttonStyle(.bordered)
    }

    private var status: String {
        var parts = [media.pixels.description, media.sizeText]
        if let movie = media.movie { parts.append(movie.audioTracks > 0 ? "Audio" : "No audio") }
        if !media.isSaved {
            parts.insert(state.copied ? "Copied · Temporary file" : "Temporary file", at: 0)
        } else if state.copied {
            parts.append("Copied")
        }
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
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        if reduceTransparency {
            content
                .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.separator))
        } else if #available(macOS 26, *), !prefersMaterial {
            content.glassEffect(.regular, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        } else {
            content
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.separator))
        }
    }
}
