import AppKit
import AVFoundation

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, AppActions {
    private let model = AppModel()
    private var status: StatusController?
    private var settings: SettingsWindow?
    private let preview = PreviewWindow()
    private var quitPending = false
    private var testing: Bool {
        let env = ProcessInfo.processInfo.environment
        return env["XCTestConfigurationFilePath"] != nil || env["XCTestSessionIdentifier"] != nil
            || NSClassFromString("XCTestCase") != nil
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard !testing else { return }
        model.actions = self
        installMenu()
        status = StatusController(model: model)
        model.shortcuts.onAction = { [weak self] action in self?.model.execute(action) }
        model.shortcuts.install()
        model.capture.changed = { [weak self] in self?.didChangeCapture() }
        model.capture.willCapture = { [weak self] in self?.status?.hideCaptureUI() }
        model.capture.completed = { [weak self] result, request, warning in
            self?.didFinish(result, request: request, warning: warning)
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(willSleep), name: NSWorkspace.willSleepNotification, object: nil
        )
        NotificationCenter.default.addObserver(self, selector: #selector(deviceRemoved(_:)),
                                               name: AVCaptureDevice.wasDisconnectedNotification, object: nil)
        model.refresh()
        if !UserDefaults.standard.bool(forKey: "didShowWelcome") {
            UserDefaults.standard.set(true, forKey: "didShowWelcome")
            status?.show()
        }
        LaunchMetrics.mark("did-finish-launching")
        DispatchQueue.main.async { LaunchMetrics.mark("first-run-loop") }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        if !testing { model.refresh() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { status?.show() }
        return true
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        model.capture.screensChanged()
        model.repeatable = model.selector.repeatableRegion
    }

    @objc private func willSleep() {
        model.capture.interrupt("Recording stopped because the Mac went to sleep.")
    }

    @objc nonisolated private func deviceRemoved(_ notification: Notification) {
        guard let device = notification.object as? AVCaptureDevice, device.hasMediaType(.audio) else { return }
        Task { @MainActor [weak self] in
            guard let self, self.model.capture.request?.mode == .recording,
                  self.model.capture.request?.video.microphone == true,
                  AVCaptureDevice.default(for: .audio) == nil else { return }
            self.model.capture.interrupt("The microphone disconnected.")
        }
    }

    private func didChangeCapture() {
        if model.capture.phase == .preparing {
            status?.dismiss()
            settings?.hide()
            preview.close()
        }
        status?.update()
    }

    private func didFinish(_ result: Result<CapturedMedia, Error>?, request: CaptureRequest, warning: String?) {
        if quitPending {
            quitPending = false
            if case .failure(let error) = result {
                NSApp.reply(toApplicationShouldTerminate: false)
                report(error)
            } else {
                NSApp.reply(toApplicationShouldTerminate: true)
            }
            return
        }
        model.scanUnfinished()
        guard let result else { return }
        switch result {
        case .failure(let error): report(error)
        case .success(let media):
            Task { @MainActor [weak self] in
                guard let self else { return }
                var copied = false
                if request.copyPNG && media.isImage {
                    do { try await ImageFile.copy(media.url); copied = true }
                    catch { self.report(error, title: "Saved, but couldn’t copy the image") }
                }
                guard self.model.capture.isIdle, self.model.capture.latest == media else { return }
                self.status?.confirm(copied ? "Screenshot saved and copied" : "Capture saved")
                if request.preview { self.preview.open(media, model: self.model, copied: copied) }
                if let warning { self.notice("Recording stopped and saved", text: warning) }
            }
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let capture = model.capture
        if capture.isIdle { return .terminateNow }
        if quitPending { return .terminateLater }
        if capture.canStop {
            let alert = NSAlert()
            alert.messageText = "Stop recording and quit?"
            alert.informativeText = "SnapShadows will finish saving before it quits."
            alert.addButton(withTitle: "Stop and Save")
            alert.addButton(withTitle: "Cancel")
            alert.buttons.last?.keyEquivalent = "\u{1b}"
            guard alert.runModal() == .alertFirstButtonReturn else { return .terminateCancel }
        }
        if capture.isIdle { return .terminateNow }
        quitPending = true
        if capture.phase.isCancellable { capture.cancel() } else { capture.stop() }
        return .terminateLater
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.shortcuts.uninstall()
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        NotificationCenter.default.removeObserver(self)
    }

    func dismissPanel() { status?.dismiss() }

    func openSettings(_ section: SettingsSection) {
        dismissPanel()
        if settings == nil { settings = SettingsWindow(model: model) }
        settings?.open(section)
    }

    func openPreview(_ media: CapturedMedia) {
        dismissPanel()
        guard checkExists(media) else { return }
        preview.open(media, model: model)
    }

    func openFolder() {
        dismissPanel()
        let folder = model.preferences.folder
        Task { @MainActor in
            do {
                try await MediaStore().validate(folder, recording: false)
                if !NSWorkspace.shared.open(folder) { throw CaptureIssue.notWritable }
            } catch { report(error, title: "Can’t open the capture folder") }
        }
    }

    func reveal(_ media: CapturedMedia) {
        dismissPanel()
        guard checkExists(media) else { return }
        NSWorkspace.shared.activateFileViewerSelecting([media.url])
    }

    private func checkExists(_ media: CapturedMedia) -> Bool {
        guard FileManager.default.isReadableFile(atPath: media.url.path) else {
            notice("File unavailable", text: "The capture may have moved. Check the original folder in Finder.")
            return false
        }
        return true
    }

    func copy(_ media: CapturedMedia) {
        guard media.isImage, checkExists(media) else { return }
        Task { @MainActor in
            do {
                try await ImageFile.copy(media.url)
                status?.confirm("Screenshot copied")
            } catch { report(error, title: "Couldn’t copy the screenshot") }
        }
    }

    @objc func showAbout() {
        dismissPanel()
        NSApp.activate()
        NSApp.orderFrontStandardAboutPanel(options: [.credits: NSAttributedString(string: "Capture without compromise.\nBy ShadowCode")])
    }

    private func notice(_ title: String, text: String) {
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        alert.runModal()
    }

    private func report(_ error: Error, title: String = "Capture couldn’t finish") {
        NSApp.activate()
        let issue = error as? CaptureIssue
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = error.localizedDescription
        let action: (() -> Void)?
        if let location = issue?.recoveryURL {
            alert.addButton(withTitle: "Show in Finder")
            action = { NSWorkspace.shared.activateFileViewerSelecting([location]) }
        } else if issue == .screenPermission || issue == .microphonePermission {
            alert.addButton(withTitle: "Open System Settings")
            action = { self.model.permissions.openPrivacy(microphone: issue == .microphonePermission) }
        } else if issue == .notWritable || issue == .insufficientDisk {
            alert.addButton(withTitle: "Choose Folder…")
            action = { self.model.chooseFolder() }
        } else { action = nil }
        alert.addButton(withTitle: action == nil ? "OK" : "Dismiss")
        if alert.runModal() == .alertFirstButtonReturn { action?() }
    }

    @objc private func showSettings() { openSettings(.general) }
    @objc private func showPanel() { status?.show() }

    private func installMenu() {
        let menu = NSMenu()
        let app = NSMenu(title: "SnapShadows")
        func item(_ title: String, _ action: Selector, _ key: String, target: AnyObject? = nil) {
            let entry = app.addItem(withTitle: title, action: action, keyEquivalent: key)
            entry.target = target
        }
        item("About SnapShadows", #selector(showAbout), "", target: self)
        app.addItem(.separator())
        item("Capture Panel", #selector(showPanel), "n", target: self)
        item("Settings…", #selector(showSettings), ",", target: self)
        app.addItem(.separator())
        item("Close Window", #selector(NSWindow.performClose(_:)), "w")
        item("Quit SnapShadows", #selector(NSApplication.terminate(_:)), "q")
        let root = NSMenuItem()
        root.submenu = app
        menu.addItem(root)
        NSApp.mainMenu = menu
    }
}
