// Run with swift scripts/check-popover.swift PID [--escape] for an isolated, idle QA copy.
// Uses Accessibility and window geometry only. No screen pixels are captured.
import AppKit
import ApplicationServices

func fail(_ reason: String) -> Never {
    FileHandle.standardError.write(Data((reason + "\n").utf8))
    exit(1)
}

let checkEscape = CommandLine.arguments.count == 3 && CommandLine.arguments.last == "--escape"
let checkRecent = CommandLine.arguments.count == 3 && CommandLine.arguments.last == "--recent"
guard CommandLine.arguments.count == 2 || checkEscape || checkRecent, let pid = Int32(CommandLine.arguments[1]),
      let identifier = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier,
      identifier.hasPrefix("studio.shadowfetch.crucible.snapshadows."),
      AXIsProcessTrusted() else { fail("Provide an isolated SnapShadows QA PID and Accessibility access.") }

func visible() -> Bool {
    guard let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID)
        as? [[String: Any]] else { fail("Window list unavailable") }
    return windows.contains { window in
        guard (window["kCGWindowOwnerPID"] as? Int32) == pid,
              let bounds = window["kCGWindowBounds"] as? [String: Any],
              let width = bounds["Width"] as? Double else { return false }
        return width > 160
    }
}

let app = AXUIElementCreateApplication(pid)
var menu: CFTypeRef?
var children: CFTypeRef?
guard !visible(),
      AXUIElementCopyAttributeValue(app, kAXExtrasMenuBarAttribute as CFString, &menu) == .success,
      let menu, CFGetTypeID(menu) == AXUIElementGetTypeID(),
      AXUIElementCopyAttributeValue(menu as! AXUIElement, kAXChildrenAttribute as CFString, &children) == .success,
      let buttons = children as? [AXUIElement], buttons.count == 1
else { fail("Close the test app’s other windows and check the status item.") }

// check-recent.sh creates this disposable app and a tagged copy of the repository sample.
if checkRecent {
    guard identifier == "studio.shadowfetch.crucible.snapshadows.recent.test",
          let copy = NSRunningApplication(processIdentifier: pid)?.bundleURL,
          copy.deletingLastPathComponent().standardizedFileURL == Bundle.main.executableURL?.deletingLastPathComponent().standardizedFileURL
    else { fail("Use scripts/check-recent.sh to create the isolated test copy.") }
    let directory = copy.deletingLastPathComponent().appendingPathComponent("Captures")
    let original = directory.appendingPathComponent("First.png")
    let renamed = directory.appendingPathComponent("Renamed.png")
    let clock = ContinuousClock()

    func attribute(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
        var value: CFTypeRef?
        AXUIElementCopyAttributeValue(element, key as CFString, &value)
        return value
    }

    func findButton(_ element: AXUIElement, name: String, depth: Int = 0) -> AXUIElement? {
        guard depth < 20 else { return nil }
        if attribute(element, kAXRoleAttribute) as? String == "AXButton",
           attribute(element, kAXDescriptionAttribute) as? String == "Open " + name
            || attribute(element, kAXTitleAttribute) as? String == "Open " + name {
            return element
        }
        for child in attribute(element, kAXChildrenAttribute) as? [AXUIElement] ?? [] {
            if let button = findButton(child, name: name, depth: depth + 1) { return button }
        }
        return nil
    }

    func waitFor(_ label: String, match: (AXUIElement) -> AXUIElement?) -> AXUIElement {
        let deadline = clock.now + .seconds(3)
        repeat {
            for window in attribute(app, kAXWindowsAttribute) as? [AXUIElement] ?? [] {
                if let item = match(window) { return item }
            }
            Thread.sleep(forTimeInterval: 0.03)
        } while clock.now < deadline
        fail("Missing " + label)
    }

    func press(_ element: AXUIElement) {
        guard AXUIElementPerformAction(element, kAXPressAction as CFString) == .success
        else { fail("Press failed.") }
    }

    for trial in 0...5 {
        let name = trial == 0 ? original.lastPathComponent : renamed.lastPathComponent
        if trial == 1 { try FileManager.default.moveItem(at: original, to: renamed) }
        let start = clock.now
        press(buttons[0])
        let item = waitFor("Recent button for " + name) { findButton($0, name: name) }
        let listed = clock.now
        press(item)
        let preview = waitFor("preview of " + name) { window in
            let title = attribute(window, kAXTitleAttribute) as? String
            return title == name + " – " + directory.lastPathComponent ? window : nil
        }
        print("trial", trial, "listed", start.duration(to: listed), "preview", listed.duration(to: clock.now))
        guard let close = attribute(preview, kAXCloseButtonAttribute), CFGetTypeID(close) == AXUIElementGetTypeID()
        else { fail("Preview has no close button.") }
        press(close as! AXUIElement)
        Thread.sleep(forTimeInterval: 0.4)
        guard !visible() else { fail("Preview did not close.") }
    }
    exit(0)
}

// Retain the original sequence check even if one missed press shifts the
// rest of the run. Report individual state changes separately for diagnosis.
var misses = 0
var unchanged = 0
var betweenPresses = 0
var previous = false
for index in 0..<40 {
    let before = visible()
    if before != previous { betweenPresses += 1 }
    guard AXUIElementPerformAction(buttons[0], kAXPressAction as CFString) == .success else {
        fail("Status item stopped responding.")
    }
    Thread.sleep(forTimeInterval: 0.42)
    let observed = visible()
    if before == observed {
        unchanged += 1
        let active = NSRunningApplication(processIdentifier: pid)?.isActive == true
        print("Press \(index + 1) did not change visibility, active=\(active)")
    }
    previous = observed
    let expected = index.isMultiple(of: 2)
    if observed != expected {
        misses += 1
        print("Press \(index + 1) expected visible=\(expected), observed visible=\(observed)")
    }
}
print("Unchanged presses \(unchanged), changes between presses \(betweenPresses)")
guard misses == 0 else { fail("Unexpected visibility after \(misses) of 40 presses.") }
guard unchanged == 0, betweenPresses == 0 else { fail("Popover changed outside a requested transition.") }
print("All 40 popover visibility checks passed.")

if checkEscape {
    guard identifier.hasSuffix(".test") else { fail("Escape requires the isolated .test application.") }
    for index in 1...12 {
        guard AXUIElementPerformAction(buttons[0], kAXPressAction as CFString) == .success else {
            fail("Cannot open panel for Escape trial.")
        }
        Thread.sleep(forTimeInterval: 0.35)
        guard visible() else { fail("Panel did not stay open in trial \(index).") }
        for down in [true, false] {
            guard NSRunningApplication(processIdentifier: pid)?.bundleIdentifier == identifier,
                  let event = CGEvent(keyboardEventSource: nil, virtualKey: 53, keyDown: down)
            else { fail("Test application or key event unavailable.") }
            event.postToPid(pid)
        }
        Thread.sleep(forTimeInterval: 0.35)
        guard !visible() else { fail("Escape failed in trial \(index).") }
    }
    print("All 12 Escape checks passed.")
}
