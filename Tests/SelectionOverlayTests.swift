import AppKit
import XCTest
@testable import SnapShadows

/// Drives the real region chooser view with synthetic events. Nothing is posted to the window
/// server and no window is shown: the view receives the events directly, as AppKit would deliver them.
@MainActor
final class SelectionOverlayTests: XCTestCase {
    private final class Outcome {
        var accepted: [DisplayChoice] = []
        var cancelled = 0
    }

    private func canvas(mode: CaptureMode = .screenshot, target: CaptureTarget = .region,
                        captureOnRelease: Bool = true) throws -> (SelectorCanvas, Outcome, NSScreen) {
        let screen = try XCTUnwrap(NSScreen.main ?? NSScreen.screens.first, "Needs a display")
        let view = SelectorCanvas(screen: screen, target: target, mode: mode, captureOnRelease: captureOnRelease)
        let outcome = Outcome()
        view.onAccept = { outcome.accepted.append($0) }
        view.onCancel = { outcome.cancelled += 1 }
        return (view, outcome, screen)
    }

    private func mouse(_ type: NSEvent.EventType, _ point: CGPoint, _ flags: NSEvent.ModifierFlags = [],
                       clicks: Int = 1) -> NSEvent {
        NSEvent.mouseEvent(with: type, location: point, modifierFlags: flags, timestamp: 0, windowNumber: 0,
                           context: nil, eventNumber: 0, clickCount: clicks, pressure: 1)!
    }

    private func key(_ code: UInt16, _ flags: NSEvent.ModifierFlags = []) -> NSEvent {
        NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0,
                         context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false,
                         keyCode: code)!
    }

    private func flags(_ value: NSEvent.ModifierFlags) throws -> NSEvent {
        let event = try XCTUnwrap(CGEvent(keyboardEventSource: nil, virtualKey: 56, keyDown: !value.isEmpty))
        event.type = .flagsChanged
        event.flags = value.contains(.shift) ? .maskShift : []
        return try XCTUnwrap(NSEvent(cgEvent: event))
    }

    /// Down at `from`, one or more drags, then up at `to`. Flags apply per phase.
    private func drag(_ view: SelectorCanvas, from: CGPoint, to: CGPoint, down: NSEvent.ModifierFlags = [],
                      moving: NSEvent.ModifierFlags = [], up: NSEvent.ModifierFlags = []) {
        view.mouseDown(with: mouse(.leftMouseDown, from, down))
        let middle = CGPoint(x: (from.x + to.x) / 2, y: (from.y + to.y) / 2)
        view.mouseDragged(with: mouse(.leftMouseDragged, middle, moving))
        view.mouseDragged(with: mouse(.leftMouseDragged, to, moving))
        view.mouseUp(with: mouse(.leftMouseUp, to, up))
    }

    private func pixels(_ view: SelectorCanvas) -> String? { view.accessibilityValue() as? String }

    func testReleasingAFinishedDragCapturesThatRegionOnce() throws {
        let (view, outcome, screen) = try canvas()
        drag(view, from: CGPoint(x: 100, y: 100), to: CGPoint(x: 400, y: 288))
        XCTAssertEqual(outcome.accepted.count, 1)
        let region = try XCTUnwrap(outcome.accepted.first?.region)
        XCTAssertEqual(outcome.accepted.first?.id, screen.displayID)
        let scale = screen.backingScaleFactor
        XCTAssertEqual(region.pixels, PixelSize(width: Int(300 * scale), height: Int(188 * scale)))
        // Display-local, top-left origin.
        XCTAssertEqual(region.sourceRect.origin.y, screen.frame.height - 288)
        XCTAssertEqual(outcome.cancelled, 0)
    }

    func testShiftAtAnyPointOfTheDragKeepsTheOutline() throws {
        // Shift down before the button, only during the move, released just before the button,
        // or pressed mid-drag with no other event carrying it: all keep the outline.
        let variants: [(down: NSEvent.ModifierFlags, moving: NSEvent.ModifierFlags, up: NSEvent.ModifierFlags)] = [
            (.shift, [], []), ([], .shift, []), ([], [], .shift)
        ]
        for variant in variants {
            let (view, outcome, _) = try canvas()
            drag(view, from: CGPoint(x: 50, y: 50), to: CGPoint(x: 250, y: 150),
                 down: variant.down, moving: variant.moving, up: variant.up)
            XCTAssertTrue(outcome.accepted.isEmpty, "\(variant)")
            XCTAssertNotNil(pixels(view), "The outline stays for adjusting")
        }
        let (view, outcome, _) = try canvas()
        view.mouseDown(with: mouse(.leftMouseDown, CGPoint(x: 50, y: 50)))
        view.mouseDragged(with: mouse(.leftMouseDragged, CGPoint(x: 120, y: 90)))
        view.flagsChanged(with: try flags(.shift))
        view.flagsChanged(with: try flags([]))
        view.mouseDragged(with: mouse(.leftMouseDragged, CGPoint(x: 250, y: 150)))
        view.mouseUp(with: mouse(.leftMouseUp, CGPoint(x: 250, y: 150)))
        XCTAssertTrue(outcome.accepted.isEmpty, "A Shift tap during the drag is latched")
        // Return then confirms the adjusted outline.
        view.keyDown(with: key(36))
        XCTAssertEqual(outcome.accepted.count, 1)
    }

    func testAdjustingAnOutlineNeverCapturesButANewDragDoes() throws {
        let (view, outcome, _) = try canvas()
        drag(view, from: CGPoint(x: 100, y: 100), to: CGPoint(x: 300, y: 300), down: .shift)
        XCTAssertEqual(pixels(view).map { !$0.isEmpty }, true)
        // Move from inside, then resize from the top-right handle.
        drag(view, from: CGPoint(x: 200, y: 200), to: CGPoint(x: 240, y: 220))
        drag(view, from: CGPoint(x: 340, y: 320), to: CGPoint(x: 380, y: 360))
        XCTAssertTrue(outcome.accepted.isEmpty)
        // Arrow keys and Option-arrows adjust without capturing.
        view.keyDown(with: key(124))
        view.keyDown(with: key(126, .option))
        XCTAssertTrue(outcome.accepted.isEmpty)
        // A fresh drag outside the outline, without Shift, is a new capture.
        drag(view, from: CGPoint(x: 600, y: 500), to: CGPoint(x: 700, y: 560))
        XCTAssertEqual(outcome.accepted.count, 1)
        XCTAssertEqual(outcome.accepted.first?.region?.sourceRect.width, 100)
    }

    func testClicksTinyDragsRecordingsAndTheSettingNeverCaptureOnRelease() throws {
        // A plain click and a one-point drag clear the outline.
        let (click, clickOutcome, _) = try canvas()
        click.mouseDown(with: mouse(.leftMouseDown, CGPoint(x: 80, y: 80)))
        click.mouseUp(with: mouse(.leftMouseUp, CGPoint(x: 80, y: 80)))
        drag(click, from: CGPoint(x: 80, y: 80), to: CGPoint(x: 81, y: 300))
        XCTAssertTrue(clickOutcome.accepted.isEmpty)
        XCTAssertNil(pixels(click))

        for (mode, onRelease) in [(CaptureMode.recording, true), (.screenshot, false)] {
            let (view, outcome, _) = try canvas(mode: mode, captureOnRelease: onRelease)
            drag(view, from: CGPoint(x: 100, y: 100), to: CGPoint(x: 400, y: 300))
            XCTAssertTrue(outcome.accepted.isEmpty, "\(mode) onRelease=\(onRelease)")
            XCTAssertNotNil(pixels(view))
            // A double-click inside the outline confirms it.
            view.mouseDown(with: mouse(.leftMouseDown, CGPoint(x: 200, y: 200), clicks: 2))
            XCTAssertEqual(outcome.accepted.count, 1)
        }
    }

    func testSpaceCenteredSelectionWaitsAndEscapeCancels() throws {
        let (view, outcome, _) = try canvas()
        view.keyDown(with: key(49))
        XCTAssertNotNil(pixels(view))
        XCTAssertTrue(outcome.accepted.isEmpty)
        view.keyDown(with: key(53))
        XCTAssertEqual(outcome.cancelled, 1)
        XCTAssertTrue(outcome.accepted.isEmpty)
        // Right-click cancels too.
        view.rightMouseDown(with: mouse(.rightMouseDown, CGPoint(x: 10, y: 10)))
        XCTAssertEqual(outcome.cancelled, 2)
    }

    func testEscapeDuringADragDoesNotCaptureOnRelease() throws {
        let (view, outcome, _) = try canvas()
        view.mouseDown(with: mouse(.leftMouseDown, CGPoint(x: 100, y: 100)))
        view.mouseDragged(with: mouse(.leftMouseDragged, CGPoint(x: 300, y: 300)))
        view.keyDown(with: key(53))
        view.mouseUp(with: mouse(.leftMouseUp, CGPoint(x: 300, y: 300)))
        XCTAssertEqual(outcome.cancelled, 1)
        XCTAssertTrue(outcome.accepted.isEmpty, "A cancelled drag must not report a capture afterwards")
    }

    func testSpaceDuringDragDoesNotAutoCaptureOnMouseUp() throws {
        let (view, outcome, _) = try canvas()
        view.mouseDown(with: mouse(.leftMouseDown, CGPoint(x: 100, y: 100)))
        view.mouseDragged(with: mouse(.leftMouseDragged, CGPoint(x: 200, y: 200)))
        // Space replaces the outline with a centered selection; releasing the mouse must not auto-capture it.
        view.keyDown(with: key(49))
        view.mouseUp(with: mouse(.leftMouseUp, CGPoint(x: 200, y: 200)))
        XCTAssertTrue(outcome.accepted.isEmpty, "Space-centered selection must wait for confirmation")
        XCTAssertNotNil(pixels(view))
    }

    func testDisplayTargetsAcceptOnClick() throws {
        let (view, outcome, screen) = try canvas(target: .display)
        view.mouseDown(with: mouse(.leftMouseDown, CGPoint(x: 10, y: 10)))
        XCTAssertEqual(outcome.accepted.count, 1)
        XCTAssertNil(outcome.accepted.first?.region)
        XCTAssertEqual(outcome.accepted.first?.id, screen.displayID)
    }
}
