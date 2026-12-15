import AppKit
import Observation

@MainActor
protocol AppActions: AnyObject {
    func dismissPanel()
    func openSettings(_ section: SettingsSection)
    func openPreview(_ media: CapturedMedia)
    func openFolder()
    func copy(_ media: CapturedMedia)
    func reveal(_ media: CapturedMedia)
    func showAbout()
}

@MainActor @Observable
final class AppModel {
    let preferences: Preferences
    let permissions: Permissions
    let selector = TargetSelector()
    let shortcuts: Shortcuts
    let capture: CaptureCoordinator
    @ObservationIgnored weak var actions: (any AppActions)?
    var mode: CaptureMode = .screenshot
    var repeatable: DisplayRegion?
    var settingsSection: SettingsSection = .general

    init(defaults: any PreferenceStore = UserDefaults.standard) {
        preferences = Preferences(defaults: defaults)
        permissions = Permissions(defaults: defaults)
        shortcuts = Shortcuts(defaults: defaults)
        capture = CaptureCoordinator(permissions: permissions, selector: selector)
    }

    func refresh() {
        permissions.refresh()
        repeatable = selector.repeatableRegion
    }

    func start(_ target: CaptureTarget, repeatLast: Bool = false) {
        guard capture.isIdle else { return }
        let last = repeatLast ? selector.repeatableRegion : nil
        guard !repeatLast || last != nil else {
            repeatable = nil
            NSSound.beep()
            return
        }
        actions?.dismissPanel()
        capture.start(preferences.request(mode, target, repeating: last))
    }

    func execute(_ action: ShortcutAction) {
        if let (mode, target) = action.capture {
            guard capture.isIdle else { return }
            self.mode = mode
            start(target)
        } else if capture.phase.isCancellable {
            capture.cancel()
        } else {
            capture.stop()
        }
    }

    func chooseFolder() {
        actions?.dismissPanel()
        preferences.chooseFolder()
    }
}

enum SettingsSection: String, CaseIterable, Identifiable {
    case general, recording, shortcuts, privacy
    var id: String { rawValue }
    var name: String { rawValue.capitalized }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .recording: "video"
        case .shortcuts: "keyboard"
        case .privacy: "hand.raised"
        }
    }
}
