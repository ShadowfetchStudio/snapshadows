import ImageIO
import SwiftUI
import UniformTypeIdentifiers

/// The selection is always integral, in source pixels measured from the upper left.
struct CropRegion: Equatable, Sendable {
    let size: CGSize
    private(set) var rect: CGRect

    init(image: CGImage) {
        size = CGSize(width: image.width, height: image.height)
        let bounds = CGRect(origin: .zero, size: size)
        rect = bounds.insetBy(dx: floor(size.width / 4), dy: floor(size.height / 4))
    }

    func fitted(in canvas: CGSize) -> CGRect {
        let scale = min(canvas.width / size.width, canvas.height / size.height)
        let width = scale * size.width, height = scale * size.height
        return CGRect(x: (canvas.width - width) / 2, y: (canvas.height - height) / 2,
                      width: width, height: height)
    }

    @discardableResult
    mutating func select(from start: CGPoint, to end: CGPoint, in canvas: CGSize) -> Bool {
        let frame = fitted(in: canvas)
        guard frame.width > 0, frame.height > 0 else { return false }
        func pixel(_ point: CGPoint) -> CGPoint {
            CGPoint(x: min(size.width, max(0, ((point.x - frame.minX) * size.width / frame.width).rounded())),
                    y: min(size.height, max(0, ((point.y - frame.minY) * size.height / frame.height).rounded())))
        }
        let a = pixel(start), b = pixel(end)
        let next = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
        guard !next.isEmpty else { return false }
        rect = next
        return true
    }

    func box(in canvas: CGSize) -> CGRect {
        let frame = fitted(in: canvas)
        let factor = frame.width / size.width
        return CGRect(x: frame.minX + rect.minX * factor, y: frame.minY + rect.minY * factor,
                      width: rect.width * factor, height: rect.height * factor)
    }

    /// Always derive the delta from the initial selection, even after crossing an edge.
    func dragging(from start: CGPoint, to end: CGPoint, in canvas: CGSize) -> Self {
        let box = box(in: canvas)
        let factor = fitted(in: canvas).width / size.width
        guard factor > 0 else { return self }
        let delta = CGPoint(x: ((end.x - start.x) / factor).rounded(), y: ((end.y - start.y) / factor).rounded())
        let bounds = CGRect(origin: .zero, size: size)
        var result = self
        if let handle = Self.handles(in: box).first(where: {
            let anchor = $0.anchor(in: box)
            return abs(anchor.x - start.x) <= 7 && abs(anchor.y - start.y) <= 7
        }) {
            let anchor = handle.anchor(in: rect)
            let point = CGPoint(x: anchor.x + delta.x, y: anchor.y + delta.y)
            let next = SelectionGeometry.resized(rect, handle: handle, to: point, within: bounds)
            if !next.isEmpty { result.rect = next }
        } else if box.contains(start) {
            result.rect = SelectionGeometry.moved(rect, by: delta, within: bounds)
        } else {
            result.select(from: start, to: end, in: canvas)
        }
        return result
    }

    static func handles(in box: CGRect) -> [SelectionGeometry.Handle] {
        if min(box.width, box.height) < 20 { return [] }
        if min(box.width, box.height) < 44 { return [.topLeft, .topRight, .bottomLeft, .bottomRight] }
        return SelectionGeometry.Handle.allCases
    }

    mutating func adjust(dx: CGFloat, dy: CGFloat, resize: Bool) {
        if resize {
            rect.size.width = min(size.width - rect.minX, max(1, rect.width + dx))
            rect.size.height = min(size.height - rect.minY, max(1, rect.height + dy))
        } else {
            rect.origin.x = min(size.width - rect.width, max(0, rect.minX + dx))
            rect.origin.y = min(size.height - rect.height, max(0, rect.minY + dy))
        }
    }

    var dimensions: String { "\(Int(rect.width)) × \(Int(rect.height)) px" }
}

/// Encode only selected pixels. Never offer the original URL or its metadata as a fallback.
struct CropExport: Transferable {
    let image: CGImage
    let region: CropRegion

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { item in try await item.png() }
    }

    private func selectedImage() throws -> CGImage {
        guard image.width == Int(region.size.width), image.height == Int(region.size.height),
              let cropped = image.cropping(to: region.rect) else { throw CocoaError(.fileWriteUnknown) }
        return cropped
    }

    func save(in folder: URL) async throws -> CapturedMedia {
        try await MediaStore().saveImage(selectedImage(), in: folder, naming: FileNaming("Crop {date} at {time}"))
    }

    func png() async throws -> Data {
        try await Task.detached(priority: .userInitiated) {
            let data = NSMutableData()
            let cropped = try selectedImage()
            guard let output = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)
            else { throw CocoaError(.fileWriteUnknown) }
            CGImageDestinationAddImage(output, cropped, nil)
            guard CGImageDestinationFinalize(output) else { throw CocoaError(.fileWriteUnknown) }
            return data as Data
        }.value
    }

    @MainActor
    func copy(to pasteboard: NSPasteboard) async throws {
        try await ClipboardWrite.perform(on: pasteboard) {
            let data = try await png()
            let item = NSPasteboardItem()
            guard item.setData(data, forType: .png) else { throw CocoaError(.fileWriteUnknown) }
            return item
        }
    }
}

/// A flipped local view keeps the original drag anchor across SwiftUI updates.
/// Commit the release position too, even if the system coalesced interim events.
struct CropPointer: NSViewRepresentable {
    let image: CGImage
    @Binding var selection: CropRegion?

    func makeNSView(context: Context) -> Canvas { Canvas(self) }

    func updateNSView(_ view: Canvas, context: Context) {
        view.input = self
        view.window?.invalidateCursorRects(for: view)
    }

    final class Canvas: NSView {
        var input: CropPointer
        private var start: (point: CGPoint, selection: CropRegion?)?

        init(_ input: CropPointer) {
            self.input = input
            super.init(frame: .zero)
            setAccessibilityElement(false)
        }

        required init?(coder: NSCoder) { nil }
        override var isFlipped: Bool { true }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func resetCursorRects() {
            addCursorRect(bounds, cursor: .crosshair)
            guard let region = input.selection else { return }
            let box = region.box(in: bounds.size)
            addCursorRect(box, cursor: .openHand)
            for handle in CropRegion.handles(in: box) {
                let point = handle.anchor(in: box)
                let cursor: NSCursor = switch handle {
                case .left, .right: .resizeLeftRight
                case .top, .bottom: .resizeUpDown
                default: .crosshair
                }
                addCursorRect(CGRect(x: point.x - 7, y: point.y - 7, width: 14, height: 14), cursor: cursor)
            }
        }

        override func mouseDown(with event: NSEvent) {
            start = (convert(event.locationInWindow, from: nil), input.selection)
        }

        override func mouseDragged(with event: NSEvent) {
            guard let start else { return }
            let end = convert(event.locationInWindow, from: nil)
            if let origin = start.selection {
                input.selection = origin.dragging(from: start.point, to: end, in: bounds.size)
            } else {
                var next = CropRegion(image: input.image)
                if next.select(from: start.point, to: end, in: bounds.size) { input.selection = next }
            }
        }

        override func mouseUp(with event: NSEvent) {
            mouseDragged(with: event)
            start = nil
        }
    }
}

struct CropCanvas: View {
    let image: CGImage
    @Binding var selection: CropRegion?
    @FocusState private var focused: Bool

    var body: some View {
        GeometryReader { geometry in
            let region = selection ?? CropRegion(image: image)
            let frame = region.fitted(in: geometry.size)
            let box = region.box(in: geometry.size)
            ZStack(alignment: .topLeading) {
                Image(decorative: image, scale: 1).resizable()
                    .frame(width: frame.width, height: frame.height)
                    .position(x: frame.midX, y: frame.midY)
                if selection != nil {
                    Path { path in
                        path.addRect(frame)
                        path.addRect(box)
                    }.fill(.black.opacity(0.55), style: FillStyle(eoFill: true))
                    Path(box).stroke(.black, lineWidth: 3)
                    Path(box).stroke(.white, lineWidth: 1.5)
                    ForEach(CropRegion.handles(in: box), id: \.self) { handle in
                        RoundedRectangle(cornerRadius: 2)
                            .fill(.white)
                            .overlay(RoundedRectangle(cornerRadius: 2).stroke(.black.opacity(0.75)))
                            .frame(width: 8, height: 8)
                            .position(handle.anchor(in: box))
                    }
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .overlay { CropPointer(image: image, selection: $selection) }
        }
        .padding(22)
        .focusable(selection != nil)
        .focused($focused)
        .onChange(of: selection != nil, initial: true) { focused = selection != nil }
        .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow]) { key in
            let step: CGFloat = key.modifiers.contains(.shift) ? 10 : 1
            guard selection != nil else { return .ignored }
            selection?.adjust(dx: key.key == .leftArrow ? -step : key.key == .rightArrow ? step : 0,
                          dy: key.key == .upArrow ? -step : key.key == .downArrow ? step : 0,
                          resize: key.modifiers.contains(.option))
            return .handled
        }
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isImage)
        .accessibilityLabel(selection == nil ? "Screenshot fitted to window" : "Crop selection")
        .accessibilityValue(selection.map {
            "\($0.dimensions), left \(Int($0.rect.minX)), top \(Int($0.rect.minY))"
        } ?? "")
        .accessibilityHint(selection == nil ? "Press Command K to crop." :
            "Arrows move. Option and arrows resize. Shift changes ten pixels at a time.")
        .help(selection == nil ? "Drag to crop or press ⌘K" : "Drag inside to move, outside to redraw, or use the handles to resize")
    }
}

private struct CropActionStyle: LabelStyle {
    let compact: Bool
    func makeBody(configuration: Configuration) -> some View {
        if compact {
            Label(configuration).labelStyle(.iconOnly)
        } else {
            Label(configuration).labelStyle(.titleAndIcon)
        }
    }
}

struct CropControls: View {
    let image: CGImage
    @Binding var selection: CropRegion?
    private var region: CropRegion { selection ?? CropRegion(image: image) }
    @State private var compact = true
    let model: AppModel
    let cancel: () -> Void
    @State private var copying: Task<Void, Never>?
    @State private var message: String?
    @State private var saving = false
    @State private var saved: (CropRegion, CapturedMedia)?
    @State private var failed = false

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(region.dimensions).font(.callout.weight(.medium).monospacedDigit())
                Text(message ?? detail)
                    .font(.caption).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle)
                    .help(message ?? detail)
            }
            .accessibilityElement(children: .combine)
            .frame(minWidth: 155, alignment: .leading)
            Spacer(minLength: 0)
            // One live button set. Hidden layout alternatives can retain old key equivalents.
            actions.labelStyle(CropActionStyle(compact: compact))
                .layoutPriority(1)
        }
        .onGeometryChange(for: Bool.self) { $0.size.width < 640 } action: { compact = $0 }
        .onChange(of: region) {
            copying?.cancel()
            message = nil
        }
        .onDisappear { copying?.cancel() }
        .alert("Couldn’t copy the crop", isPresented: $failed) {
            Button("OK") {}
        } message: { Text("Your original is unchanged. Try a smaller selection.") }
    }

    private var detail: String {
        if saving { return "Saving PNG…" }
        if let saved, saved.0 == region { return "Saved · " + saved.1.name }
        return "Drag inside to move · Outside to redraw"
    }

    private var actions: some View {
        HStack(spacing: 8) {
            Button("Done", action: cancel).keyboardShortcut(.cancelAction)
                .disabled(saving)
                .help("Return to the original without changing it (Esc)")
            if let saved, saved.0 == region {
                Button { model.actions?.reveal(saved.1) } label: {
                    Label("Show in Finder", systemImage: "folder")
                }
                .help("Show \(saved.1.name) in Finder")
                .keyboardShortcut("r")
            } else {
                Button {
                    guard !saving, let selection else { return }
                    let export = CropExport(image: image, region: selection)
                    saving = true
                    message = nil
                    let folder = model.preferences.folder
                    Task {
                        defer { saving = false }
                        do {
                            let result = try await export.save(in: folder)
                            saved = (export.region, result)
                            model.refreshHistory()
                        } catch { model.actions?.reportCropFailure(error) }
                    }
                } label: { Label("Save Crop", systemImage: "square.and.arrow.down") }
                .help("Save a separate PNG in \(model.preferences.folder.lastPathComponent) (⌘S)")
                .keyboardShortcut("s")
                .disabled(saving)
            }
            ShareLink(item: CropExport(image: image, region: region), preview: SharePreview("Cropped screenshot")) {
                Label("Share Crop", systemImage: "square.and.arrow.up")
            }
            .id(region.rect)
            .help("Share just the selected pixels as PNG")
            Button("Copy Crop") {
                guard let selection else { return }
                let export = CropExport(image: image, region: selection)
                copying = Task {
                    defer { copying = nil }
                    do {
                        try await export.copy(to: .general)
                        message = "Copied selection"
                    } catch is CancellationError {
                        if !Task.isCancelled { message = "Clipboard changed · Copy again" }
                    } catch { failed = true }
                }
            }
            .keyboardShortcut("c")
            .buttonStyle(.borderedProminent)
            .disabled(copying != nil)
        }
        .fixedSize()
    }
}
