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
    func save(_ media: CapturedMedia)
    func reportCropFailure(_ error: Error)
    func trash(_ media: CapturedMedia)
    func openRecent(_ url: URL)
    func recoverUnfinished()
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
    var unfinished: [URL] = []
    /// The newest finished captures in the save folder, newest first.
    var recent: [URL] = []
    var startupFreeBytes: Int64?

    // A local advisory based on interrupted test runs, not an OS minimum.
    // The recording destination may be a completely different volume.
    var recordingStorageWarning: String? {
        guard mode == .recording, let bytes = startupFreeBytes, bytes >= 0, bytes < 12 << 30 else { return nil }
        let amount = ByteCountFormatter.string(fromByteCount: bytes, countStyle: .binary)
        return "Startup disk: \(amount) free. Free up space before a long recording, even when saving externally."
    }
    @ObservationIgnored private var scannedFolder: URL?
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
        refreshHistory(coalesce: true)
    }

    /// Lists leftovers away from the main actor. A capture in progress owns its own staged
    /// file, so the folder is only scanned while idle.
    func refreshHistory(coalesce: Bool = false) {
        guard capture.isIdle else { return }
        let folder = preferences.folder
        if scannedFolder != folder {
            // Do not show names from the old folder while waiting for the new volume.
            scannedFolder = folder
            recent = []
            unfinished = []
        }
        scan?.cancel()
        scan = Task { [weak self] in
            // Only activation events need coalescing. Do not delay a known file change.
            if coalesce {
                do { try await Task.sleep(for: .milliseconds(45)) } catch { return }
            }
            guard !Task.isCancelled else { return }
            let worker = Task.detached(priority: .utility) {
                let system = try? FileManager.default.attributesOfFileSystem(forPath: "/")
                let free = (system?[.systemFreeSize] as? NSNumber)?.int64Value
                return (MediaStore.history(in: folder), free)
            }
            let ((found, latest), free) = await withTaskCancellationHandler {
                await worker.value
            } onCancel: {
                worker.cancel()
            }
            guard let self, !Task.isCancelled, self.capture.isIdle, self.preferences.folder == folder else { return }
            self.startupFreeBytes = free
            if self.unfinished != found { self.unfinished = found }
            if self.recent != latest { self.recent = latest }
        }
    }

    func revealUnfinished() {
        actions?.dismissPanel()
        let existing = unfinished.filter { FileManager.default.fileExists(atPath: $0.path) }
        if !existing.isEmpty { NSWorkspace.shared.activateFileViewerSelecting(existing) }
        refreshHistory()
    }

    func recoverUnfinished() {
        actions?.recoverUnfinished()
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

/// What Quit does in each capture phase. Shutdown, restart and log out never wait on a
/// question: a recording is stopped and saved, and macOS waits for the reply.
enum TerminationPlan: Equatable {
    case quitNow, askThenStop, stopAndWait, cancelAndWait, keepWaiting

    static func decide(_ phase: CapturePhase, quitPending: Bool, poweringOff: Bool) -> Self {
        if phase == .idle { return .quitNow }
        if quitPending { return .keepWaiting }
        if phase.isCancellable { return .cancelAndWait }
        if phase == .recording || phase == .starting { return poweringOff ? .stopAndWait : .askThenStop }
        return .stopAndWait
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
