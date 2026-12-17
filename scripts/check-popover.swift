// Run with swift scripts/check-popover.swift PID [--escape] for an isolated, idle QA copy.
// Uses Accessibility and window geometry only. No screen pixels are captured.
import AppKit
import ApplicationServices

func fail(_ reason: String) -> Never {
    FileHandle.standardError.write(Data((reason + "\n").utf8))
    exit(1)
}

let checkEscape = CommandLine.arguments.count == 3 && CommandLine.arguments.last == "--escape"
guard CommandLine.arguments.count == 2 || checkEscape, let pid = Int32(CommandLine.arguments[1]),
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
