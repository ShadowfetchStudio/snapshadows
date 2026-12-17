// Run with swift scripts/menu-latency.swift PID [presses] for an isolated, idle QA copy.
// Presses the test copy's status item through Accessibility and times how long its panel
// window takes to appear, then closes it the same way. Window geometry only; no pixels.
import AppKit
import ApplicationServices

func fail(_ reason: String) -> Never {
    FileHandle.standardError.write(Data((reason + "\n").utf8))
    exit(1)
}

let arguments = CommandLine.arguments
guard arguments.count >= 2, let pid = Int32(arguments[1]),
      let identifier = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier,
      identifier.hasPrefix("studio.shadowfetch.crucible.snapshadows."),
      AXIsProcessTrusted() else { fail("Provide an isolated SnapShadows QA PID and Accessibility access.") }
let presses = arguments.count > 2 ? Int(arguments[2]) ?? 20 : 20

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
else { fail("Close the test app's other windows and check the status item.") }

/// Milliseconds from the press until the window list reports the wanted state, or nil after 2 s.
func press(until wanted: Bool) -> Double? {
    let began = DispatchTime.now().uptimeNanoseconds
    guard AXUIElementPerformAction(buttons[0], kAXPressAction as CFString) == .success else {
        fail("Status item stopped responding.")
    }
    while true {
        let elapsed = Double(DispatchTime.now().uptimeNanoseconds - began) / 1e6
        if visible() == wanted { return elapsed }
        if elapsed > 2000 { return nil }
        usleep(1000)
    }
}

var opens: [Double] = []
var closes: [Double] = []
var missed = 0
for _ in 0..<presses {
    if let ms = press(until: true) { opens.append(ms) } else { missed += 1; continue }
    Thread.sleep(forTimeInterval: 0.6)
    if let ms = press(until: false) { closes.append(ms) } else { missed += 1 }
    Thread.sleep(forTimeInterval: 0.6)
}
func summary(_ values: [Double]) -> String {
    guard !values.isEmpty else { return "none" }
    let sorted = values.sorted()
    return String(format: "first=%.1f p50=%.1f p95=%.1f max=%.1f n=%d", values[0], sorted[sorted.count / 2],
                  sorted[min(sorted.count - 1, Int(Double(sorted.count - 1) * 0.95))], sorted.last!, sorted.count)
}
print("MENU open_ms \(summary(opens)) | close_ms \(summary(closes)) | missed=\(missed)")
