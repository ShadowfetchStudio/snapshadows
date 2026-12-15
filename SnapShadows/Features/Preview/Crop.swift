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

    func png() async throws -> Data {
        try await Task.detached(priority: .userInitiated) {
            let data = NSMutableData()
            guard image.width == Int(region.size.width), image.height == Int(region.size.height),
                  let cropped = image.cropping(to: region.rect),
                  let output = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)
            else { throw CocoaError(.fileWriteUnknown) }
            CGImageDestinationAddImage(output, cropped, nil)
            guard CGImageDestinationFinalize(output) else { throw CocoaError(.fileWriteUnknown) }
            return data as Data
        }.value
    }

    @MainActor
    func copy(to pasteboard: NSPasteboard) async throws {
        let data = try await png()
        try Task.checkCancellation()
        let item = NSPasteboardItem()
        guard item.setData(data, forType: .png) else { throw CocoaError(.fileWriteUnknown) }
        pasteboard.clearContents()
        guard pasteboard.writeObjects([item]) else { throw CocoaError(.fileWriteUnknown) }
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
            let factor = frame.width / region.size.width
            let box = CGRect(x: frame.minX + region.rect.minX * factor,
                             y: frame.minY + region.rect.minY * factor,
                             width: region.rect.width * factor, height: region.rect.height * factor)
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
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 1).onChanged { value in
                var next = region
                if next.select(from: value.startLocation, to: value.location, in: geometry.size) {
                    selection = next
                }
            })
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
        .help(selection == nil ? "Drag to crop or press ⌘K" : "Drag a new selection or use arrow keys to adjust")
    }
}

struct CropControls: View {
    let image: CGImage
    let region: CropRegion
    let cancel: () -> Void
    @State private var copying: Task<Void, Never>?
    @State private var copied = false
    @State private var failed = false

    var body: some View {
        let export = CropExport(image: image, region: region)
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(copied ? "Copied · \(region.dimensions)" : region.dimensions)
                    .font(.callout.weight(.medium).monospacedDigit())
                Text("Drag to select · Arrows move · ⌥ arrows resize")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Button("Cancel", action: cancel).keyboardShortcut(.cancelAction)
            ShareLink(item: export, preview: SharePreview("Cropped screenshot")) {
                Label("Share Crop", systemImage: "square.and.arrow.up")
            }.help("Share just the selected pixels as PNG")
            Button("Copy Crop") {
                copying = Task {
                    defer { copying = nil }
                    do {
                        try await export.copy(to: .general)
                        copied = true
                    } catch is CancellationError {
                    } catch { failed = true }
                }
            }
            .keyboardShortcut("c")
            .buttonStyle(.borderedProminent)
            .disabled(copying != nil)
        }
        .onChange(of: region) {
            copying?.cancel()
            copied = false
        }
        .onDisappear { copying?.cancel() }
        .alert("Couldn’t copy the crop", isPresented: $failed) {
            Button("OK") {}
        } message: { Text("Your original is unchanged. Try a smaller selection.") }
    }
}
