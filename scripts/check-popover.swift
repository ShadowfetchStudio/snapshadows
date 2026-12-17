// Run with swift scripts/check-popover.swift PID for an isolated, idle QA copy.
// Uses Accessibility and window geometry only. No screen pixels are captured.
import AppKit
import ApplicationServices

func fail(_ reason: String) -> Never {
    FileHandle.standardError.write(Data((reason + "\n").utf8))
    exit(1)
}

guard CommandLine.arguments.count == 2, let pid = Int32(CommandLine.arguments[1]),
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

var misses = 0
for index in 0..<40 {
    guard AXUIElementPerformAction(buttons[0], kAXPressAction as CFString) == .success else {
        fail("Status item stopped responding.")
    }
    Thread.sleep(forTimeInterval: 0.42)
    let observed = visible()
    let expected = index.isMultiple(of: 2)
    if observed != expected {
        misses += 1
        print("Press \(index + 1) expected visible=\(expected), observed visible=\(observed)")
    }
}
guard misses == 0 else { fail("Unexpected visibility after \(misses) of 40 presses.") }
print("All 40 popover visibility checks passed.")
