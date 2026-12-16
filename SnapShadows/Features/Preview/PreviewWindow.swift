import AVKit
import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// Image loading and PNG encoding can complete out of order. Commit only the
/// latest request for this board, and respect copies made by another app.
@MainActor
enum ClipboardWrite {
    private static var pending: [NSPasteboard.Name: UUID] = [:]

    static func perform(on board: NSPasteboard, prepare: () async throws -> NSPasteboardItem) async throws {
        try Task.checkCancellation()
        let id = UUID()
        let change = board.changeCount
        pending[board.name] = id
        defer {
            if pending[board.name] == id { pending[board.name] = nil }
        }
        let item = try await prepare()
        try Task.checkCancellation()
        guard pending[board.name] == id, board.changeCount == change else { throw CancellationError() }
        board.clearContents()
        guard board.writeObjects([item]) else { throw CocoaError(.fileWriteUnknown) }
    }
}

enum ImageFile {
    static func isReadable(_ type: String?) -> Bool {
        guard let type else { return false }
        return ImageFormat.allCases.contains { $0.typeIdentifier == type }
    }

    static func load(_ url: URL, maxPixels: Int? = nil) async throws -> CGImage {
        try await Task.detached(priority: .userInitiated) {
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  isReadable(CGImageSourceGetType(source) as String?) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            let image: CGImage?
            if let maxPixels {
                // Thumbnails decode a downsampled copy instead of the full Retina image.
                let options = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                               kCGImageSourceCreateThumbnailWithTransform: true,
                               kCGImageSourceThumbnailMaxPixelSize: maxPixels] as CFDictionary
                image = CGImageSourceCreateThumbnailAtIndex(source, 0, options)
            } else {
                let options = [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
                image = CGImageSourceCreateImageAtIndex(source, 0, options)
            }
            guard let image else { throw CocoaError(.fileReadCorruptFile) }
            return image
        }.value
    }

    /// PNG files go to the clipboard unchanged. JPEG and HEIC are offered in their own
    /// format and as PNG, because many apps only accept PNG or TIFF when pasting.
    @MainActor
    static func copy(_ url: URL, to pasteboard: NSPasteboard = .general) async throws {
        try await ClipboardWrite.perform(on: pasteboard) {
            let payload = try await Task.detached(priority: .userInitiated) { () -> [(String, Data)] in
                try autoreleasepool {
                    let data = try Data(contentsOf: url)
                    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                          let type = CGImageSourceGetType(source) as String?, isReadable(type),
                          CGImageSourceGetStatus(source) == .statusComplete else {
                        throw CocoaError(.fileReadCorruptFile)
                    }
                    if type == UTType.png.identifier { return [(type, data)] }
                    let decodeOptions = [kCGImageSourceShouldCache: false] as CFDictionary
                    guard let image = CGImageSourceCreateImageAtIndex(source, 0, decodeOptions) else {
                        throw CocoaError(.fileReadCorruptFile)
                    }
                    let png = NSMutableData()
                    guard let output = CGImageDestinationCreateWithData(png, UTType.png.identifier as CFString, 1, nil)
                    else { throw CocoaError(.fileWriteUnknown) }
                    CGImageDestinationAddImage(output, image, nil)
                    guard CGImageDestinationFinalize(output) else { throw CocoaError(.fileWriteUnknown) }
                    return [(type, data), (UTType.png.identifier, png as Data)]
                }
            }.value
            let item = NSPasteboardItem()
            for (type, data) in payload {
                guard item.setData(data, forType: NSPasteboard.PasteboardType(type)) else { throw CocoaError(.fileWriteUnknown) }
            }
            return item
        }
    }
}

enum MediaInfo {
    /// Reads size and duration for a file chosen from Recent Captures.
    static func load(_ url: URL) async throws -> CapturedMedia {
        let bytes = try await Task.detached(priority: .userInitiated) {
            guard url.isFileURL else { throw CocoaError(.fileReadUnsupportedScheme) }
            let values = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
            guard values.isRegularFile == true, let size = values.fileSize, size > 0 else {
                throw CocoaError(.fileReadCorruptFile)
            }
            return Int64(size)
        }.value
        try Task.checkCancellation()
        if url.pathExtension.lowercased() == "mov" {
            let asset = AVURLAsset(url: url)
            let duration = try await asset.load(.duration).seconds
            guard let video = try await asset.loadTracks(withMediaType: .video).first else {
                throw CocoaError(.fileReadCorruptFile)
            }
            let pixels = try PixelSize(points: try await video.load(.naturalSize), scale: 1)
            let fps = try await video.load(.nominalFrameRate)
            let audio = try await asset.loadTracks(withMediaType: .audio).count
            let info = MovieInfo(pixels: pixels, duration: duration.isFinite ? duration : 0,
                                 audioTracks: audio, nominalFPS: fps)
            return CapturedMedia(url: url, pixels: pixels, byteCount: bytes, movie: info)
        }
        let pixels = try await Task.detached(priority: .userInitiated) { () -> PixelSize in
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  ImageFile.isReadable(CGImageSourceGetType(source) as String?),
                  CGImageSourceGetStatus(source) == .statusComplete,
                  let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
                  let width = properties[kCGImagePropertyPixelWidth] as? Int,
                  let height = properties[kCGImagePropertyPixelHeight] as? Int else {
                throw CocoaError(.fileReadCorruptFile)
            }
            return PixelSize(width: width, height: height)
        }.value
        return CapturedMedia(url: url, pixels: pixels, byteCount: bytes, movie: nil)
    }
}

@MainActor
final class PreviewWindow: NSObject, NSWindowDelegate {
    private var window: NSWindow?
    private var player: AVPlayer?
    private var shown: URL?

    func replace(_ old: URL, with media: CapturedMedia, model: AppModel) {
        guard shown == old, window != nil else { return }
        open(media, model: model)
    }

    func closeIfShowing(_ url: URL) {
        if shown == url { close() }
    }

    func open(_ media: CapturedMedia, model: AppModel, copied: Bool = false) {
        close()
        shown = media.url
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
        window.subtitle = media.isSaved ? media.url.deletingLastPathComponent().lastPathComponent : "Temporary file"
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
        shown = nil
    }

    func windowWillClose(_ notification: Notification) {
        player?.pause()
        player?.replaceCurrentItem(with: nil)
        player = nil
        window = nil
        shown = nil
    }
}

struct MediaPreview: View {
    let model: AppModel
    let media: CapturedMedia
    let player: AVPlayer?
    let copied: Bool

    @State private var image: CGImage?
    @State private var failed = false
    @State var crop: CropRegion?
    @State private var actualSize = false
    @State private var compactActions = false
    @State private var confirmTrash = false
    @Environment(\.displayScale) private var scale

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Color(nsColor: .underPageBackgroundColor)
                if let player {
                    VideoPlayer(player: player)
                        .onDisappear { player.pause() }
                } else if let image {
                    if actualSize && crop == nil {
                        GeometryReader { geometry in
                            ScrollView([.horizontal, .vertical]) {
                                Image(decorative: image, scale: scale).interpolation(.none)
                                    .frame(minWidth: geometry.size.width, minHeight: geometry.size.height)
                                    .accessibilityLabel("Screenshot at actual size")
                            }
                        }
                    } else {
                        CropCanvas(image: image, selection: $crop)
                    }
                } else if failed {
                    ContentUnavailableView("Can’t open the image", systemImage: "photo.badge.exclamationmark",
                                           description: Text("Check that the file is still in the capture folder."))
                } else {
                    ProgressView("Opening image…")
                }
            }
            .clipped()
            Divider()
            Group {
                if let image, crop != nil {
                    CropControls(image: image, selection: $crop, model: model) { self.crop = nil }
                } else {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(details)
                                .font(.callout.weight(.medium).monospacedDigit())
                                .help(details)
                            Text(secondary)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .truncationMode(.middle)
                                .help(secondary)
                        }
                        .lineLimit(1)
                        .accessibilityElement(children: .combine)
                        .frame(minWidth: 180, alignment: .leading)
                        Spacer(minLength: 0)
                        // One live button set. ViewThatFits keeps hidden branches alive with duplicate shortcuts.
                        actions.labelStyle(PreviewActionStyle(compact: compactActions))
                            .layoutPriority(1)
                    }
                    .onGeometryChange(for: Bool.self) { $0.size.width < 680 } action: { compactActions = $0 }
                }
            }
            .confirmationDialog("Move “\(media.name)” to the Trash?", isPresented: $confirmTrash) {
                Button("Move to Trash", role: .destructive) { model.actions?.trash(media) }
            } message: {
                Text("You can put it back from the Trash in Finder.")
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(.bar)
        }
        .frame(minWidth: 578, minHeight: 340)
        .task(id: media.url) {
            if media.isImage {
                do { image = try await ImageFile.load(media.url) }
                catch { failed = true }
            }
        }
    }

    private var actions: some View {
        HStack(spacing: 8) {
            if media.isImage {
                Button {
                    if let image { crop = CropRegion(image: image) }
                } label: { Label("Crop", systemImage: "crop") }
                .keyboardShortcut("k")
                .disabled(image == nil)
                .help("Copy or share a selection without changing the original (⌘K)")
                Button { actualSize.toggle() } label: {
                    Label(actualSize ? "Fit to Window" : "Actual Size",
                          systemImage: actualSize ? "arrow.down.right.and.arrow.up.left" : "1.magnifyingglass")
                }
                .help(actualSize ? "Fit to window (⌘1)" : "Show at actual pixel size (⌘1)")
                .keyboardShortcut("1")
                .disabled(image == nil)
                Button { model.actions?.copy(media) } label: { Label("Copy", systemImage: "doc.on.doc") }
                    .help("Copy the image (⌘C)")
                    .keyboardShortcut("c")
                    .disabled(failed)
            }
            if media.isSaved {
                Button { model.actions?.reveal(media) } label: {
                    Label("Show in Finder", systemImage: "folder")
                }
                .help("Show in Finder (⌘R)")
                .keyboardShortcut("r")
            } else {
                Button { model.actions?.save(media) } label: {
                    Label("Save", systemImage: "square.and.arrow.down")
                }
                .buttonStyle(.borderedProminent)
                .help("Move the temporary file to \(model.preferences.folder.lastPathComponent) (⌘S)")
                .keyboardShortcut("s")
            }
            ShareLink(item: media.url) { Label("Share", systemImage: "square.and.arrow.up") }
                .labelStyle(.iconOnly)
                .help("Share the file")
            Divider().frame(height: 18)
            Button(role: .destructive) { confirmTrash = true } label: {
                Label("Move to Trash", systemImage: "trash")
            }
            .labelStyle(.iconOnly)
            .help("Move to Trash (⌘⌫)")
            .keyboardShortcut(.delete, modifiers: .command)
        }
        .buttonStyle(.bordered)
        .fixedSize()
    }

    private var details: String {
        "\(media.pixels)  ·  \(media.url.pathExtension.uppercased())  ·  \(media.sizeText)"
    }

    private var secondary: String {
        if let movie = media.movie {
            return RecordingStatus.timestamp(movie.duration) + (movie.audioTracks > 0 ? "  ·  Audio included" : "  ·  No audio")
        }
        if !media.isSaved { return copied ? "Copied · Temporary file" : "Temporary file · Save to keep" }
        return copied ? "Saved and copied to the clipboard" : "Saved in \(media.url.deletingLastPathComponent().lastPathComponent)"
    }
}

private struct PreviewActionStyle: LabelStyle {
    let compact: Bool
    func makeBody(configuration: Configuration) -> some View {
        if compact {
            Label(configuration).labelStyle(.iconOnly)
        } else {
            Label(configuration).labelStyle(.titleAndIcon)
        }
    }
}
