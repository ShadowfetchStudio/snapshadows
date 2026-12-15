import XCTest
@testable import SnapShadows

final class GeometryTests: XCTestCase {
    func testLandscapePortraitAndUltraWide() throws {
        let samples = [
            (3840, 2160, 1920, 1080),
            (2160, 3840, 608, 1080),
            (5120, 1440, 1920, 540),
            (2560, 1600, 1728, 1080),
            (601, 303, 600, 302),
            (16, 16, 16, 16)
        ]
        for (w, h, x, y) in samples {
            XCTAssertEqual(try PixelSize(width: w, height: h).fitted(to: .fullHD),
                           PixelSize(width: x, height: y))
        }
    }

    func testEveryPresetStaysInsideBothTheSourceAndTheCap() throws {
        for preset in VideoPreset.allCases {
            for width in stride(from: 320, through: 5200, by: 113) {
                for height in stride(from: 270, through: 3900, by: 177) {
                    let input = PixelSize(width: width, height: height)
                    let fit = try input.fitted(to: preset)
                    let factor = min(1, Double(preset.bounds.width) / Double(width),
                                     Double(preset.bounds.height) / Double(height))
                    XCTAssertLessThanOrEqual(fit.width, min(preset.bounds.width, width))
                    XCTAssertLessThanOrEqual(fit.height, min(preset.bounds.height, height))
                    XCTAssertEqual(fit.width % 2, 0)
                    XCTAssertEqual(fit.height % 2, 0)
                    XCTAssertEqual(Double(fit.width), Double(width) * factor, accuracy: 1.001)
                    XCTAssertEqual(Double(fit.height), Double(height) * factor, accuracy: 1.001)
                }
            }
        }
    }

    func testInvalidOrExtremeDimensionsAreRejected() {
        XCTAssertThrowsError(try PixelSize(width: 2, height: 1200).fitted(to: .fullHD))
        XCTAssertThrowsError(try PixelSize(width: 20, height: 30_000).fitted(to: .hd))
        XCTAssertThrowsError(try PixelSize(points: .zero, scale: 1))
        XCTAssertThrowsError(try PixelSize(points: CGSize(width: CGFloat.infinity, height: 1), scale: 1))
        XCTAssertThrowsError(try PixelSize(points: CGSize(width: 10, height: 10), scale: .nan))
    }

    func testNegativeOriginRetinaFlipsYAndRoundsBothEdges() throws {
        let region = try DisplayRegion(displayID: 42,
                                       screenFrame: CGRect(x: -1440, y: -400, width: 1440, height: 900),
                                       globalSelection: CGRect(x: -1319.6, y: -300, width: 200.8, height: 330),
                                       scale: 2)
        XCTAssertEqual(region.sourceRect, CGRect(x: 120.5, y: 470, width: 200.5, height: 330))
        XCTAssertEqual(region.pixels, PixelSize(width: 401, height: 660))
        XCTAssertTrue(region.matches(id: 42, size: CGSize(width: 1440, height: 900), scale: 2))
        XCTAssertFalse(region.matches(id: 42, size: CGSize(width: 1440, height: 900), scale: 1))
        XCTAssertFalse(region.matches(id: 43, size: CGSize(width: 1440, height: 900), scale: 2))
    }

    func testClippingAndReverseDrags() throws {
        let frame = CGRect(x: 100, y: 50, width: 800, height: 600)
        let region = try DisplayRegion(displayID: 2, screenFrame: frame,
                                       globalSelection: CGRect(x: 910, y: 680, width: -50, height: -80),
                                       scale: 1)
        XCTAssertEqual(region.sourceRect, CGRect(x: 760, y: 0, width: 40, height: 50))
        XCTAssertThrowsError(try DisplayRegion(displayID: 2, screenFrame: frame,
                                                globalSelection: .zero, scale: 2))
    }

    func testMoveAndResizeAreClampedToDisplay() {
        let bounds = CGRect(x: 0, y: 0, width: 200, height: 160)
        let selection = CGRect(x: 50, y: 40, width: 100, height: 80)
        XCTAssertEqual(SelectionGeometry.moved(selection, by: CGPoint(x: -500, y: 300), within: bounds),
                       CGRect(x: 0, y: 80, width: 100, height: 80))
        XCTAssertEqual(SelectionGeometry.resized(selection, handle: .topRight,
                                                 to: CGPoint(x: 300, y: 300), within: bounds),
                       CGRect(x: 50, y: 40, width: 150, height: 120))
        for handle in SelectionGeometry.Handle.allCases {
            XCTAssertEqual(SelectionGeometry.resized(selection, handle: handle,
                                                     to: handle.anchor(in: selection), within: bounds), selection)
        }
    }

    /// A drag that crosses from a Retina laptop onto a 1x external display keeps only the part on
    /// the display it started on, aligned to that display's own pixel grid.
    func testMixedScaleDisplaysCropOnTheirOwnPixelGrid() throws {
        let retina = CGRect(x: 0, y: 0, width: 1512, height: 982)
        let external = CGRect(x: 1512, y: 0, width: 1920, height: 1080)
        let drag = CGRect(x: 1400.3, y: 100.26, width: 400, height: 200)
        let left = try DisplayRegion(displayID: 1, screenFrame: retina, globalSelection: drag, scale: 2)
        XCTAssertEqual(left.sourceRect, CGRect(x: 1400.5, y: 681.5, width: 111.5, height: 200))
        XCTAssertEqual(left.pixels, PixelSize(width: 223, height: 400))
        let right = try DisplayRegion(displayID: 2, screenFrame: external, globalSelection: drag, scale: 1)
        XCTAssertEqual(right.sourceRect, CGRect(x: 0, y: 780, width: 288, height: 200))
        XCTAssertEqual(right.pixels, PixelSize(width: 288, height: 200))
        for region in [left, right] {
            XCTAssertEqual(region.sourceRect.width * region.scale, CGFloat(region.pixels.width))
            XCTAssertEqual(region.sourceRect.height * region.scale, CGFloat(region.pixels.height))
        }
    }

    func testFinishedScreenshotDragCapturesOnRelease() {
        let region = CGRect(x: 10, y: 20, width: 300, height: 188)
        XCTAssertEqual(SelectionRelease.decide(.draw, selection: region, mode: .screenshot,
                                               captureOnRelease: true, holdingAdjust: false), .capture)
        // Exactly the minimum size is still a deliberate selection.
        XCTAssertEqual(SelectionRelease.decide(.draw, selection: CGRect(x: 0, y: 0, width: 2, height: 2),
                                               mode: .screenshot, captureOnRelease: true, holdingAdjust: false),
                       .capture)
    }

    func testShiftSettingAndRecordingsKeepTheOutlineForAdjusting() {
        let region = CGRect(x: 10, y: 20, width: 300, height: 188)
        // Holding Shift during the drag keeps the confirm step.
        XCTAssertEqual(SelectionRelease.decide(.draw, selection: region, mode: .screenshot,
                                               captureOnRelease: true, holdingAdjust: true), .adjust)
        // The setting is off.
        XCTAssertEqual(SelectionRelease.decide(.draw, selection: region, mode: .screenshot,
                                               captureOnRelease: false, holdingAdjust: false), .adjust)
        // Recording areas always wait for Record.
        XCTAssertEqual(SelectionRelease.decide(.draw, selection: region, mode: .recording,
                                               captureOnRelease: true, holdingAdjust: false), .adjust)
        // Moving or resizing an outline that is already there is adjusting, not a new capture.
        for gesture in [SelectionRelease.Gesture.move, .resize] {
            XCTAssertEqual(SelectionRelease.decide(gesture, selection: region, mode: .screenshot,
                                                   captureOnRelease: true, holdingAdjust: false), .adjust)
        }
        // A Space-centered selection has no drag behind it.
        XCTAssertEqual(SelectionRelease.decide(nil, selection: region, mode: .screenshot,
                                               captureOnRelease: true, holdingAdjust: false), .adjust)
    }

    func testAccidentalClicksAndTinyDragsNeverCapture() {
        let tiny = [CGRect(x: 5, y: 5, width: 1.9, height: 400), CGRect(x: 5, y: 5, width: 400, height: 1),
                    CGRect(x: 5, y: 5, width: 0, height: 0), CGRect.null]
        for selection in tiny {
            for gesture in [SelectionRelease.Gesture.draw, .move, .resize] {
                XCTAssertEqual(SelectionRelease.decide(gesture, selection: selection, mode: .screenshot,
                                                       captureOnRelease: true, holdingAdjust: false),
                               .discard, "\(selection)")
            }
        }
        // A plain click clears any outline: there is no selection left to capture.
        XCTAssertEqual(SelectionRelease.decide(.draw, selection: nil, mode: .screenshot,
                                               captureOnRelease: true, holdingAdjust: false), .discard)
        XCTAssertFalse(SelectionRelease.isUsable(nil))
        XCTAssertTrue(SelectionRelease.isUsable(CGRect(x: 0, y: 0, width: 2, height: 2)))
    }
}
