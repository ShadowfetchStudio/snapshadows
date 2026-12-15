import AppKit
import AVFoundation
import Observation

@MainActor
protocol PermissionChecking: AnyObject {
    func authorize(_ request: CaptureRequest) async throws
}

@MainActor @Observable
final class Permissions: PermissionChecking {
    private(set) var screenAllowed = false
    private(set) var microphoneStatus: AVAuthorizationStatus = .notDetermined
    private let defaults: any PreferenceStore
    private static let requestedKey = "didRequestScreenAccess"

    init(defaults: any PreferenceStore = UserDefaults.standard) {
        self.defaults = defaults
    }

    enum ScreenAccess: Equatable { case allowed, notRequested, denied }

    /// "Denied" means macOS already showed its prompt and access is still off, so the next step
    /// is System Settings. Before the first request, the system prompt itself is the next step.
    var screenAccess: ScreenAccess {
        if screenAllowed { return .allowed }
        return defaults.bool(forKey: Self.requestedKey) ? .denied : .notRequested
    }

    var microphoneLabel: String {
        switch microphoneStatus {
        case .authorized: "Allowed"
        case .denied: "Denied"
        case .restricted: "Restricted"
        default: "Not requested"
        }
    }

    func refresh() {
        screenAllowed = CGPreflightScreenCaptureAccess()
        microphoneStatus = AVCaptureDevice.authorizationStatus(for: .audio)
    }

    /// Only call from an explicit capture or permission action.
    func requestScreen() {
        refresh()
        guard !screenAllowed else { return }
        if defaults.bool(forKey: Self.requestedKey) {
            openPrivacy(microphone: false)
        } else {
            defaults.set(true, forKey: Self.requestedKey)
            screenAllowed = CGRequestScreenCaptureAccess()
        }
    }

    func authorize(_ request: CaptureRequest) async throws {
        refresh()
        // Window captures use the system picker and its user-approved filter.
        // Only custom display and region selection need broad screen access.
        if request.target != .window {
            if !screenAllowed && !defaults.bool(forKey: Self.requestedKey) { requestScreen() }
            guard screenAllowed else { throw CaptureIssue.screenPermission }
        }
        if request.mode == .recording && request.video.microphone {
            if microphoneStatus == .notDetermined {
                _ = await AVCaptureDevice.requestAccess(for: .audio)
                refresh()
            }
            guard microphoneStatus == .authorized else { throw CaptureIssue.microphonePermission }
            guard AVCaptureDevice.default(for: .audio) != nil else { throw CaptureIssue.missingMicrophone }
        }
    }

    func openPrivacy(microphone: Bool) {
        let pane = microphone ? "Privacy_Microphone" : "Privacy_ScreenCapture"
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }
}
