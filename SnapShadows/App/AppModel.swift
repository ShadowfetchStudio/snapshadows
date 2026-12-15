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
    /// Partial files left by an interrupted session in the current save folder.
    private(set) var unfinished: [URL] = []
    @ObservationIgnored private var scan: Task<Void, Never>?

    init(defaults: any PreferenceStore = UserDefaults.standard) {
        preferences = Preferences(defaults: defaults)
        permissions = Permissions(defaults: defaults)
        shortcuts = Shortcuts(defaults: defaults)
        capture = CaptureCoordinator(permissions: permissions, selector: selector)
    }

    func refresh() {
        permissions.refresh()
        repeatable = selector.repeatableRegion
        scanUnfinished()
    }

    /// Lists leftovers away from the main actor. A capture in progress owns its own staged
    /// file, so the folder is only scanned while idle.
    func scanUnfinished() {
        guard capture.isIdle else { return }
        let folder = preferences.folder
        scan?.cancel()
        scan = Task { [weak self] in
            let found = await Task.detached(priority: .utility) { MediaStore.unfinishedFiles(in: folder) }.value
            guard let self, !Task.isCancelled, self.capture.isIdle, self.preferences.folder == folder else { return }
            if self.unfinished != found { self.unfinished = found }
        }
    }

    func revealUnfinished() {
        actions?.dismissPanel()
        let existing = unfinished.filter { FileManager.default.fileExists(atPath: $0.path) }
        if !existing.isEmpty { NSWorkspace.shared.activateFileViewerSelecting(existing) }
        scanUnfinished()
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
