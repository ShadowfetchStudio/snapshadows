import AVKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

enum ImageFile {
    static func load(_ url: URL) async throws -> CGImage {
        try await Task.detached(priority: .userInitiated) {
            let options = [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  CGImageSourceGetType(source) as String? == UTType.png.identifier,
                  let image = CGImageSourceCreateImageAtIndex(source, 0, options) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            return image
        }.value
    }

    @MainActor
    static func copy(_ url: URL, to pasteboard: NSPasteboard = .general) async throws {
        let data = try await Task.detached(priority: .userInitiated) {
            let data = try Data(contentsOf: url)
            guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                  CGImageSourceGetType(source) as String? == UTType.png.identifier,
                  CGImageSourceGetStatus(source) == .statusComplete else {
                throw CocoaError(.fileReadCorruptFile)
            }
            return data
        }.value
        let item = NSPasteboardItem()
        guard item.setData(data, forType: .png) else { throw CocoaError(.fileWriteUnknown) }
        pasteboard.clearContents()
        guard pasteboard.writeObjects([item]) else { throw CocoaError(.fileWriteUnknown) }
    }
}

@MainActor
final class PreviewWindow: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private var player: AVPlayer?

    func open(_ media: CapturedMedia, model: AppModel, copied: Bool = false) {
        close()
        let player = media.isImage ? nil : AVPlayer(url: media.url)
        self.player = player
        let preview = MediaPreview(model: model, media: media, player: player, copied: copied)
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 840, height: 584),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.title = media.url.lastPathComponent
        window.representedURL = media.url
        window.delegate = self
        window.contentViewController = NSHostingController(rootView: preview)
        window.contentMinSize = CGSize(width: 578, height: 340)
        window.setContentSize(NSSize(width: 840, height: 584))
        window.center()
        window.setFrameAutosaveName("SnapShadows.Preview")
        self.window = window
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func close() {
        player?.pause()
        window?.close()
        window = nil
    }

    func windowWillClose(_ notification: Notification) {
        player?.pause()
        player?.replaceCurrentItem(with: nil)
        player = nil
        window = nil
    }
}

struct MediaPreview: View {
    let model: AppModel
    let media: CapturedMedia
    let player: AVPlayer?
    let copied: Bool

    @State private var image: CGImage?
    @State private var failed = false
    @State private var actualSize = false
    @Environment(\.displayScale) private var scale

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Color(nsColor: .underPageBackgroundColor)
                if let player {
                    VideoPlayer(player: player)
                        .onDisappear { player.pause() }
                } else if let image {
                    if actualSize {
                        GeometryReader { geometry in
                            ScrollView([.horizontal, .vertical]) {
                                Image(decorative: image, scale: scale).interpolation(.none)
                                    .frame(minWidth: geometry.size.width, minHeight: geometry.size.height)
                            }
                        }
                    } else {
                        Image(decorative: image, scale: scale)
                            .resizable().scaledToFit()
                            .shadow(color: .black.opacity(0.15), radius: 8, y: 4)
                            .padding(22)
                    }
                } else if failed {
                    ContentUnavailableView("Can’t open the image", systemImage: "photo.badge.exclamationmark",
                                           description: Text("Check that the file is still in the capture folder."))
                } else {
                    ProgressView("Opening image…")
                }
            }
            .accessibilityLabel(media.isImage ? "Captured screenshot" : "Recorded movie")
            Divider()
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(details).font(.callout.weight(.medium)).lineLimit(1)
                    Text(secondary).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                if media.isImage {
                    Button(actualSize ? "Fit" : "100%") { actualSize.toggle() }
                        .help(actualSize ? "Fit to window" : "Show at actual pixel size")
                        .keyboardShortcut("1")
                    Button {
                        model.actions?.copy(media)
                    } label: { Label("Copy", systemImage: "doc.on.doc") }
                    .keyboardShortcut("c")
                }
                Button {
                    model.actions?.reveal(media)
                } label: { Label("Show in Finder", systemImage: "folder") }
                .keyboardShortcut("r")
                ShareLink(item: media.url) { Label("Share", systemImage: "square.and.arrow.up") }
                    .labelStyle(.iconOnly)
                    .help("Share the saved file")
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
        }
        .frame(minWidth: 578, minHeight: 340)
        .task(id: media.url) {
            if media.isImage {
                do { image = try await ImageFile.load(media.url) }
                catch { failed = true }
            }
        }
    }

    private var details: String {
        "\(media.pixels)  ·  \(media.url.pathExtension.uppercased())  ·  \(media.sizeText)"
    }

    private var secondary: String {
        if let movie = media.movie {
            return RecordingStatus.timestamp(movie.duration) + (movie.audioTracks > 0 ? "  ·  Audio included" : "  ·  No audio")
        }
        return copied ? "Saved and copied to the clipboard" : "Saved in \(media.url.deletingLastPathComponent().lastPathComponent)"
    }
}
