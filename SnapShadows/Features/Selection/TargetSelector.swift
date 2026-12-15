import AppKit
@preconcurrency import ScreenCaptureKit

@MainActor
final class TargetSelector: TargetSelecting {
    private var overlay: SelectionOverlay?
    private var picker: WindowPicker?
    private(set) var lastRegion: DisplayRegion?

    var repeatableRegion: DisplayRegion? {
        guard let lastRegion, NSScreen.screens.contains(where: {
            $0.displayID == lastRegion.displayID && $0.frame.size == lastRegion.displaySize
                && $0.backingScaleFactor == lastRegion.scale
        }) else { return nil }
        return lastRegion
    }

    func select(_ request: CaptureRequest) async throws -> ResolvedTarget {
        try Task.checkCancellation()
        if request.target == .window {
            NSApp.activate()
            let system = WindowPicker()
            picker = system
            let filter = try await system.pick()
            try Task.checkCancellation()
            return try ResolvedTarget(filter: filter)
        }

        let choice: DisplayChoice
        if let region = request.previousRegion {
            guard region == repeatableRegion else { throw CaptureIssue.targetLost }
            choice = DisplayChoice(id: region.displayID, region: region)
        } else {
            let chooser = SelectionOverlay(mode: request.mode, target: request.target,
                                           captureOnRelease: request.captureOnRelease)
            overlay = chooser
            choice = try await chooser.choose()
            overlay = nil
        }
        try Task.checkCancellation()
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first(where: { $0.displayID == choice.id }) else {
            throw CaptureIssue.targetLost
        }
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let ownApps = content.applications.filter { $0.processID == ownPID }
        let filter = SCContentFilter(display: display, excludingApplications: ownApps, exceptingWindows: [])
        filter.includeMenuBar = true
        let target = try ResolvedTarget(filter: filter, region: choice.region, displayID: choice.id)
        if let region = choice.region { lastRegion = region }
        return target
    }

    func cancel() {
        overlay?.cancel()
        picker?.cancel()
    }

    func cleanUp() {
        cancel()
        overlay = nil
        picker?.deactivate()
        picker = nil
    }
}

@MainActor
private final class WindowPicker: NSObject, SCContentSharingPickerObserver {
    private var continuation: CheckedContinuation<Void, Error>?
    private var selectedFilter: SCContentFilter?
    private let picker = SCContentSharingPicker.shared

    func pick() async throws -> SCContentFilter {
        var settings = SCContentSharingPickerConfiguration()
        settings.allowedPickerModes = [.singleWindow]
        settings.allowsChangingSelectedContent = false
        if let bundleID = Bundle.main.bundleIdentifier { settings.excludedBundleIDs = [bundleID] }
        picker.defaultConfiguration = settings
        picker.add(self)
        picker.isActive = true

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            self.continuation = continuation
            picker.present(using: .window)
        }
        guard let selectedFilter else { throw CaptureIssue.targetLost }
        return selectedFilter
    }

    func deactivate() {
        picker.remove(self)
        picker.isActive = false
    }

    func cancel() { resume(.failure(CancellationError())) }

    private func resume(_ result: Result<SCContentFilter, Error>) {
        guard let continuation else { return }
        self.continuation = nil
        switch result {
        case .success(let filter):
            selectedFilter = filter
            continuation.resume()
        case .failure(let error):
            continuation.resume(throwing: error)
        }
    }

    nonisolated func contentSharingPicker(_ picker: SCContentSharingPicker, didCancelFor stream: SCStream?) {
        Task { @MainActor [weak self] in self?.cancel() }
    }

    nonisolated func contentSharingPicker(_ picker: SCContentSharingPicker, didUpdateWith filter: SCContentFilter,
                                           for stream: SCStream?) {
        Task { @MainActor [weak self] in self?.resume(.success(filter)) }
    }

    nonisolated func contentSharingPickerStartDidFailWithError(_ error: Error) {
        Task { @MainActor [weak self] in self?.resume(.failure(error)) }
    }
}
