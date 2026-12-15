import CoreGraphics
import Foundation

struct PixelSize: Equatable, Sendable, CustomStringConvertible {
    let width: Int
    let height: Int

    var description: String { "\(width) × \(height)" }

    init(width: Int, height: Int) {
        self.width = width
        self.height = height
    }

    init(points: CGSize, scale: CGFloat) throws {
        let w = (points.width * scale).rounded()
        let h = (points.height * scale).rounded()
        guard scale > 0, w.isFinite, h.isFinite, w >= 1, h >= 1,
              w <= CGFloat(Int32.max), h <= CGFloat(Int32.max) else {
            throw CaptureIssue.invalidSize
        }
        self.init(width: Int(w), height: Int(h))
    }

    /// One fixed landscape box also applies to portrait sources. Never upscale.
    func fitted(to preset: VideoPreset) throws -> Self {
        guard width > 0, height > 0 else { throw CaptureIssue.invalidSize }
        let bounds = preset.bounds
        let factor = min(1, Double(bounds.width) / Double(width), Double(bounds.height) / Double(height))
        func even(_ pixels: Int) -> Int {
            // Choose the nearest even dimension within the original size and the preset.
            min(pixels / 2, Int((Double(pixels) * factor / 2).rounded())) * 2
        }
        let result = Self(width: even(width), height: even(height))
        guard result.width >= 16, result.height >= 16 else { throw CaptureIssue.invalidSize }
        return result
    }
}

/// An AppKit drag belongs to exactly one screen, even when that screen's global origin is negative.
struct DisplayRegion: Equatable, Sendable {
    let displayID: CGDirectDisplayID
    let displaySize: CGSize
    let scale: CGFloat
    /// ScreenCaptureKit uses display-local points with a top-left origin.
    let sourceRect: CGRect
    let pixels: PixelSize

    init(displayID: CGDirectDisplayID, screenFrame: CGRect, globalSelection: CGRect, scale: CGFloat) throws {
        let clipped = screenFrame.intersection(globalSelection.standardized)
        guard !clipped.isNull, !clipped.isEmpty, scale.isFinite, scale > 0 else {
            throw CaptureIssue.invalidSize
        }
        func aligned(_ value: CGFloat) -> CGFloat { (value * scale).rounded() / scale }
        let x = aligned(clipped.minX - screenFrame.minX)
        let y = aligned(screenFrame.maxY - clipped.maxY)
        let rect = CGRect(x: x, y: y,
                          width: aligned(clipped.maxX - screenFrame.minX) - x,
                          height: aligned(screenFrame.maxY - clipped.minY) - y)
        self.pixels = try PixelSize(points: rect.size, scale: scale)
        self.sourceRect = rect
        self.scale = scale
        self.displayID = displayID
        self.displaySize = screenFrame.size
    }

    func matches(id: CGDirectDisplayID, size: CGSize, scale: CGFloat) -> Bool {
        displayID == id && displaySize == size && self.scale == scale
    }
}

struct SelectionGeometry {
    enum Handle: CaseIterable {
        case bottomLeft, bottomRight, topLeft, topRight, left, right, top, bottom

        func anchor(in rect: CGRect) -> CGPoint {
            switch self {
            case .bottomLeft: CGPoint(x: rect.minX, y: rect.minY)
            case .bottomRight: CGPoint(x: rect.maxX, y: rect.minY)
            case .topLeft: CGPoint(x: rect.minX, y: rect.maxY)
            case .topRight: CGPoint(x: rect.maxX, y: rect.maxY)
            case .left: CGPoint(x: rect.minX, y: rect.midY)
            case .right: CGPoint(x: rect.maxX, y: rect.midY)
            case .top: CGPoint(x: rect.midX, y: rect.maxY)
            case .bottom: CGPoint(x: rect.midX, y: rect.minY)
            }
        }
    }

    static func moved(_ rect: CGRect, by delta: CGPoint, within bounds: CGRect) -> CGRect {
        CGRect(x: max(bounds.minX, min(rect.minX + delta.x, bounds.maxX - rect.width)),
               y: max(bounds.minY, min(rect.minY + delta.y, bounds.maxY - rect.height)),
               width: rect.width, height: rect.height)
    }

    static func resized(_ rect: CGRect, handle: Handle, to point: CGPoint, within bounds: CGRect) -> CGRect {
        var low = rect.origin
        var high = CGPoint(x: rect.maxX, y: rect.maxY)
        switch handle {
        case .left, .bottomLeft, .topLeft: low.x = point.x
        case .right, .bottomRight, .topRight: high.x = point.x
        default: break
        }
        switch handle {
        case .top, .topRight, .topLeft: high.y = point.y
        case .bottom, .bottomLeft, .bottomRight: low.y = point.y
        default: break
        }
        return CGRect(x: low.x, y: low.y, width: high.x - low.x, height: high.y - low.y)
            .standardized.intersection(bounds)
    }
}

/// What happens when the mouse button comes up in the region chooser. Kept free of AppKit
/// so the rule is testable: a fresh screenshot drag captures at once, like ⌘⇧4, unless the
/// person held Shift during the drag, turned the setting off, or is choosing a recording area.
enum SelectionRelease: Equatable {
    /// Take the screenshot now.
    case capture
    /// Keep the outline with its handles and Capture button so it can be moved or resized first.
    case adjust
    /// Too small to be intentional: clear the outline.
    case discard

    enum Gesture: Equatable { case draw, move, resize }

    /// Selections narrower or shorter than this, in points, are treated as accidental clicks.
    static let minimumSide: CGFloat = 2

    static func isUsable(_ selection: CGRect?) -> Bool {
        guard let selection, !selection.isNull else { return false }
        return selection.width >= minimumSide && selection.height >= minimumSide
    }

    static func decide(_ gesture: Gesture?, selection: CGRect?, mode: CaptureMode,
                       captureOnRelease: Bool, holdingAdjust: Bool) -> Self {
        guard isUsable(selection) else { return .discard }
        guard gesture == .draw, mode == .screenshot, captureOnRelease, !holdingAdjust else { return .adjust }
        return .capture
    }
}
