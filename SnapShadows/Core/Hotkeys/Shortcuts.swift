import AppKit
import Carbon.HIToolbox
import Observation

enum ShortcutAction: Int, CaseIterable, Codable, Sendable {
    case captureRegion = 1, captureWindow, captureDisplay
    case recordRegion, recordWindow, recordDisplay
    case stop

    var capture: (CaptureMode, CaptureTarget)? {
        switch self {
        case .captureRegion: (.screenshot, .region)
        case .captureWindow: (.screenshot, .window)
        case .captureDisplay: (.screenshot, .display)
        case .recordRegion: (.recording, .region)
        case .recordWindow: (.recording, .window)
        case .recordDisplay: (.recording, .display)
        case .stop: nil
        }
    }

    var name: String {
        guard let (mode, target) = capture else { return "Stop Recording" }
        return "\(mode.verb) \(target.name)"
    }

    var defaultKey: String {
        switch self {
        case .captureRegion: "2"
        case .captureWindow: "3"
        case .captureDisplay: "4"
        case .recordRegion: "5"
        case .recordWindow: "7"
        case .recordDisplay: "6"
        case .stop: "0"
        }
    }
}

struct Shortcut: Codable, Hashable, Sendable {
    enum Modifiers: String, Codable, CaseIterable {
        case optionShift = "⌥⇧"
        case controlOption = "⌃⌥"
        case commandOption = "⌥⌘"
        case controlShift = "⌃⇧"
        case controlOptionShift = "⌃⌥⇧"

        var mask: UInt32 {
            switch self {
            case .optionShift: UInt32(optionKey | shiftKey)
            case .controlOption: UInt32(controlKey | optionKey)
            case .commandOption: UInt32(cmdKey | optionKey)
            case .controlShift: UInt32(controlKey | shiftKey)
            case .controlOptionShift: UInt32(controlKey | optionKey | shiftKey)
            }
        }

        var eventFlags: NSEvent.ModifierFlags {
            switch self {
            case .optionShift: [.option, .shift]
            case .controlOption: [.control, .option]
            case .commandOption: [.command, .option]
            case .controlShift: [.control, .shift]
            case .controlOptionShift: [.control, .option, .shift]
            }
        }

        var name: String {
            switch self {
            case .optionShift: "Option Shift"
            case .controlOption: "Control Option"
            case .commandOption: "Option Command"
            case .controlShift: "Control Shift"
            case .controlOptionShift: "Control Option Shift"
            }
        }
    }

    // Physical key codes are independent of the active text input source.
    static let codes: [String: UInt32] = [
        "0": 29, "1": 18, "2": 19, "3": 20, "4": 21, "5": 23, "6": 22, "7": 26, "8": 28, "9": 25,
        "A": 0, "B": 11, "C": 8, "D": 2, "E": 14, "F": 3, "G": 5, "H": 4, "I": 34, "J": 38,
        "K": 40, "L": 37, "M": 46, "N": 45, "O": 31, "P": 35, "Q": 12, "R": 15, "S": 1, "T": 17,
        "U": 32, "V": 9, "W": 13, "X": 7, "Y": 16, "Z": 6
    ]

    var modifiers: Modifiers = .optionShift
    var key: String
    var enabled = true
    var label: String { modifiers.rawValue + key }

    static var standard: [ShortcutAction: Self] {
        Dictionary(uniqueKeysWithValues: ShortcutAction.allCases.map { ($0, Self(key: $0.defaultKey)) })
    }
}

@MainActor @Observable
final class Shortcuts {
    @ObservationIgnored private let defaults: any PreferenceStore
    @ObservationIgnored private var registrations: [ShortcutAction: EventHotKeyRef] = [:]
    @ObservationIgnored private var handler: EventHandlerRef?
    @ObservationIgnored private var localMonitor: Any?
    @ObservationIgnored var onAction: ((ShortcutAction) -> Void)?
    private static let defaultsKey = "shortcuts.v1"
    private static let signature: OSType = 0x534E4150 // SNAP
    private(set) var bindings: [ShortcutAction: Shortcut]
    private(set) var conflicts: Set<ShortcutAction> = []

    init(defaults: any PreferenceStore = UserDefaults.standard) {
        self.defaults = defaults
        var initial = Shortcut.standard
        if let data = defaults.data(forKey: Self.defaultsKey),
           let saved = try? JSONDecoder().decode([ShortcutAction: Shortcut].self, from: data) {
            initial.merge(saved.filter { Shortcut.codes[$0.value.key] != nil }) { _, saved in saved }
        }
        bindings = initial
    }

    func shortcut(_ action: ShortcutAction) -> Shortcut {
        bindings[action] ?? Shortcut(key: action.defaultKey)
    }

    func label(_ action: ShortcutAction) -> String? {
        let item = shortcut(action)
        return item.enabled && !conflicts.contains(action) ? item.label : nil
    }

    func label(mode: CaptureMode, target: CaptureTarget) -> String? {
        let action = ShortcutAction.allCases.first { $0.capture?.0 == mode && $0.capture?.1 == target }
        return action.flatMap { label($0) }
    }

    /// Another enabled action bound to the same combination, if any.
    func duplicate(of action: ShortcutAction) -> ShortcutAction? {
        let value = shortcut(action)
        guard value.enabled else { return nil }
        return ShortcutAction.allCases.first { $0 != action && shortcut($0).enabled && shortcut($0) == value }
    }

    func install() {
        guard handler == nil else { return }
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, raw in
            guard let event, let raw else { return OSStatus(eventNotHandledErr) }
            var hotKey = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                           EventParamType(typeEventHotKeyID), nil,
                                           MemoryLayout<EventHotKeyID>.size, nil, &hotKey)
            guard status == noErr, hotKey.signature == 0x534E4150,
                  let action = ShortcutAction(rawValue: Int(hotKey.id)) else {
                return OSStatus(eventNotHandledErr)
            }
            let manager = Unmanaged<Shortcuts>.fromOpaque(raw).takeUnretainedValue()
            // Carbon dispatches application-level hot keys on the main event loop.
            MainActor.assumeIsolated { manager.onAction?(action) }
            return noErr
        }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler)

        guard status == noErr else {
            conflicts = Set(ShortcutAction.allCases.filter { shortcut($0).enabled })
            return
        }
        registerAll()
        // Menu commands and focused controls can receive a local key-down instead of
        // an application hot-key event. Both routes use the same conflict rules.
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard !event.isARepeat else { return event }
            let code = event.keyCode
            let flags = event.modifierFlags
            let handled = MainActor.assumeIsolated {
                guard let self, let action = self.action(for: code, flags: flags) else { return false }
                self.onAction?(action)
                return true
            }
            return handled ? nil : event
        }
    }

    func action(for keyCode: UInt16, flags: NSEvent.ModifierFlags) -> ShortcutAction? {
        let modifiers = flags.intersection([.control, .option, .command, .shift])
        return ShortcutAction.allCases.first { action in
            let value = shortcut(action)
            return value.enabled && !conflicts.contains(action)
                && value.modifiers.eventFlags == modifiers && Shortcut.codes[value.key] == UInt32(keyCode)
        }
    }

    func uninstall() {
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        localMonitor = nil
        clearRegistrations()
        if let handler { RemoveEventHandler(handler) }
        handler = nil
    }

    func change(_ action: ShortcutAction, to value: Shortcut) {
        guard Shortcut.codes[value.key] != nil else { return }
        bindings[action] = value
        save()
    }

    func reset() {
        bindings = Shortcut.standard
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(bindings) { defaults.set(data, forKey: Self.defaultsKey) }
        registerAll()
    }

    private func clearRegistrations() {
        for ref in registrations.values { UnregisterEventHotKey(ref) }
        registrations.removeAll()
    }

    private func registerAll() {
        clearRegistrations()
        conflicts.removeAll()
        let active = bindings.filter { $0.value.enabled }
        for (action, item) in active {
            guard let code = Shortcut.codes[item.key] else { continue }
            if active.contains(where: { $0.key != action && $0.value == item }) {
                conflicts.insert(action)
                continue
            }
            guard handler != nil else { continue }
            let id = EventHotKeyID(signature: Self.signature, id: UInt32(action.rawValue))
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(code, item.modifiers.mask, id, GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref {
                registrations[action] = ref
            } else {
                conflicts.insert(action)
            }
        }
    }
}
