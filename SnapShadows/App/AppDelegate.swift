import AppKit
import AVFoundation

/// Serializes per-URL file mutations (`save`, `trash`) so rapid double-clicks
/// never race on the same file or trigger a spurious second error alert.
@MainActor
struct FileOperationGate {
    private var active: Set<URL> = []

    mutating func begin(_ url: URL) -> Bool {
        active.insert(url.standardizedFileURL).inserted
    }

    mutating func end(_ url: URL) {
        active.remove(url.standardizedFileURL)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, AppActions {
    private let model = AppDelegate.makeModel(testing: AppDelegate.isTesting)
    private var status: StatusController?
    private var settings: SettingsWindow?
    private let preview = PreviewWindow()
    private let quickPreview = QuickPreview()
    private var openingRecent: Task<Void, Never>?
    private var fileOps = FileOperationGate()
    private var recoveringUnfinished = false
    private var quitPending = false
    private var poweringOff = false
    private let recentMenu = NSMenu(title: "Open Recent")

    static var isTesting: Bool {
        let env = ProcessInfo.processInfo.environment
        return env["XCTestConfigurationFilePath"] != nil || env["XCTestSessionIdentifier"] != nil
            || NSClassFromString("XCTestCase") != nil
    }

    static func makeModel(testing: Bool) -> AppModel {
        AppModel(defaults: testing ? EphemeralPreferences() : UserDefaults.standard)
    }

    private var testing: Bool { Self.isTesting }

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
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(willPowerOff), name: NSWorkspace.willPowerOffNotification, object: nil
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

    @objc private func willPowerOff() { poweringOff = true }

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
            openingRecent?.cancel()
            openingRecent = nil
            settings?.hide()
            preview.close()
            quickPreview.close(animated: false)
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
        model.refreshHistory()
        guard let result else { return }
        switch result {
        case .failure(let error): report(error)
        case .success(let media):
            Task { @MainActor [weak self] in
                guard let self else { return }
                var copied = false
                var skipped = false
                if request.copiesImage && media.isImage {
                    do { try await ImageFile.copy(media.url); copied = true }
                    catch is CancellationError {
                        skipped = true
                    } catch {
                        self.report(error, title: media.isSaved ? "Saved, but couldn’t copy the image"
                                                                : "Couldn’t copy the screenshot")
                    }
                }
                guard self.model.capture.isIdle, self.model.capture.latest == media else { return }
                if skipped {
                    self.status?.inform("Newer clipboard contents kept. Open the panel to copy this screenshot.")
                } else {
                    self.status?.confirm(Self.confirmation(media, copied: copied))
                }
                switch request.preview {
                case .floating: self.quickPreview.show(media, model: self.model, copied: copied)
                case .window: self.preview.open(media, model: self.model, copied: copied)
                case .none: break
                }
                if let warning { self.notice("Recording stopped and saved", text: warning) }
            }
        }
    }

    static func confirmation(_ media: CapturedMedia, copied: Bool) -> String {
        if !media.isImage { return "Recording saved" }
        if !media.isSaved { return copied ? "Screenshot copied" : "Screenshot ready" }
        return copied ? "Screenshot saved and copied" : "Screenshot saved"
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let capture = model.capture
        switch TerminationPlan.decide(capture.phase, quitPending: quitPending, poweringOff: poweringOff) {
        case .quitNow: return .terminateNow
        case .keepWaiting: return .terminateLater
        case .askThenStop:
            let alert = NSAlert()
            alert.messageText = "Stop recording and quit?"
            alert.informativeText = "SnapShadows will finish saving the recording before it quits."
            alert.addButton(withTitle: "Stop and Save")
            alert.addButton(withTitle: "Cancel")
            alert.buttons.last?.keyEquivalent = "\u{1b}"
            guard alert.runModal() == .alertFirstButtonReturn else { return .terminateCancel }
            if capture.isIdle { return .terminateNow }
            quitPending = true
            capture.stop()
        case .stopAndWait:
            quitPending = true
            capture.stop()
        case .cancelAndWait:
            quitPending = true
            capture.cancel()
        }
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
        openingRecent?.cancel()
        openingRecent = nil
        dismissPanel()
        quickPreview.close(animated: false)
        guard checkExists(media) else { return }
        preview.open(media, model: model)
    }

    func openRecent(_ url: URL) {
        dismissPanel()
        openingRecent?.cancel()
        openingRecent = Task { @MainActor in
            do {
                let media = try await MediaInfo.load(url)
                guard !Task.isCancelled, model.capture.isIdle else { return }
                openPreview(media)
            } catch {
                guard !Task.isCancelled, model.capture.isIdle else { return }
                notice("Can’t open the capture",
                       text: "“\(url.lastPathComponent)” may have moved or be damaged. Open the capture folder to look for it.")
                model.refreshHistory()
            }
        }
    }

    /// Moves a clipboard-only screenshot into the capture folder.
    func save(_ media: CapturedMedia) {
        guard fileOps.begin(media.url) else { return }
        guard checkExists(media) else {
            fileOps.end(media.url)
            return
        }
        let folder = model.preferences.folder
        Task { @MainActor in
            defer { fileOps.end(media.url) }
            do {
                let saved = try await MediaStore().adopt(media, into: folder)
                model.capture.updateLatest(media.url, to: saved)
                quickPreview.replace(media.url, with: saved)
                preview.replace(media.url, with: saved, model: model)
                status?.confirm("Screenshot saved")
                model.refreshHistory()
            } catch { report(error, title: "Couldn’t save the screenshot") }
        }
    }

    /// Moves the file to the Trash, where the user can still put it back. Never deletes outright.
    func trash(_ media: CapturedMedia) {
        guard fileOps.begin(media.url) else { return }
        guard checkExists(media) else {
            fileOps.end(media.url)
            return
        }
        Task { @MainActor in
            defer { fileOps.end(media.url) }
            do {
                let url = media.url
                try await Task.detached(priority: .userInitiated) {
                    try FileManager.default.trashItem(at: url, resultingItemURL: nil)
                }.value
                model.capture.updateLatest(media.url, to: nil)
                if quickPreview.media?.url == media.url { quickPreview.close() }
                preview.closeIfShowing(media.url)
                status?.confirm("Moved to Trash")
                model.refreshHistory()
            } catch {
                notice("Couldn’t move the capture to the Trash",
                       text: "Check that you can change files in \(media.url.deletingLastPathComponent().lastPathComponent), then try again in Finder.")
            }
        }
    }

    /// Promotes any playable `.partial.mov` files into normal recordings. Unplayable files are never modified.
    func recoverUnfinished() {
        guard !recoveringUnfinished, model.capture.isIdle else { return }
        let candidates = model.unfinished.filter { $0.pathExtension.lowercased() == "mov" }
        guard !candidates.isEmpty else { return }
        recoveringUnfinished = true
        let naming = FileNaming(model.preferences.values.filenamePattern)
        Task { @MainActor in
            defer { recoveringUnfinished = false }
            let store = MediaStore()
            var recovered: [CapturedMedia] = []
            for url in candidates {
                if let saved = try? await store.recoverUnfinished(url, naming: naming) {
                    recovered.append(saved)
                }
            }
            model.refreshHistory()
            if let last = recovered.last {
                let title = recovered.count == 1 ? "Recovered 1 recording" : "Recovered \(recovered.count) recordings"
                status?.confirm(title)
                if recovered.count == 1 {
                    preview.open(last, model: model)
                }
            } else {
                notice("No playable recordings found",
                       text: "The unfinished files could not be played and were left untouched. Open them in Finder to inspect them.")
            }
        }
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
        quickPreview.close()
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
            } catch is CancellationError {
                status?.inform("Clipboard changed · copy skipped")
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

    func reportCropFailure(_ error: Error) {
        report(error, title: "Couldn’t save the crop")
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
        } else if issue == .unsupportedFormat {
            alert.addButton(withTitle: "Open Settings")
            action = { self.openSettings(.general) }
        } else if issue == .notWritable || issue == .insufficientDisk {
            alert.addButton(withTitle: "Choose Folder…")
            action = { self.model.chooseFolder() }
        } else { action = nil }
        alert.addButton(withTitle: action == nil ? "OK" : "Dismiss")
        if alert.runModal() == .alertFirstButtonReturn { action?() }
    }

    @objc private func showSettings() { openSettings(.general) }
    @objc private func showShortcuts() { openSettings(.shortcuts) }
    @objc private func showPanel() { status?.show() }
    @objc private func showFolder() { openFolder() }
    @objc private func stopRecording() { model.execute(.stop) }

    @objc private func runCapture(_ sender: NSMenuItem) {
        guard let action = ShortcutAction(rawValue: sender.tag) else { return }
        model.execute(action)
    }

    @objc private func openRecentItem(_ sender: NSMenuItem) {
        if let url = sender.representedObject as? URL { openRecent(url) }
    }

    @objc private func showHelp() {
        if let url = URL(string: "https://github.com/ShadowfetchStudio/snapshadows#readme") {
            NSWorkspace.shared.open(url)
        }
    }

    /// The menu bar appears while SnapShadows is active (panel, settings or preview open).
    /// Capture items show the global shortcuts; the global handler runs them, so a press is never doubled.
    private func installMenu() {
        let menu = NSMenu()
        func submenu(_ title: String, _ build: (NSMenu) -> Void) -> NSMenu {
            let sub = NSMenu(title: title)
            build(sub)
            let root = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            root.submenu = sub
            menu.addItem(root)
            return sub
        }
        func add(_ menu: NSMenu, _ title: String, _ action: Selector?, _ key: String = "",
                 _ modifiers: NSEvent.ModifierFlags = .command, target: AnyObject? = nil) -> NSMenuItem {
            let entry = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
            entry.keyEquivalentModifierMask = modifiers
            entry.target = target
            return entry
        }
        _ = submenu("SnapShadows") { app in
            _ = add(app, "About SnapShadows", #selector(showAbout), target: self)
            app.addItem(.separator())
            _ = add(app, "Settings…", #selector(showSettings), ",", target: self)
            app.addItem(.separator())
            _ = add(app, "Hide SnapShadows", #selector(NSApplication.hide(_:)), "h")
            _ = add(app, "Hide Others", #selector(NSApplication.hideOtherApplications(_:)), "h", [.command, .option])
            app.addItem(.separator())
            _ = add(app, "Quit SnapShadows", #selector(NSApplication.terminate(_:)), "q")
        }
        _ = submenu("File") { file in
            _ = add(file, "Capture Panel", #selector(showPanel), "n", target: self)
            _ = add(file, "Open Capture Folder", #selector(showFolder), "o", target: self)
            let recent = file.addItem(withTitle: "Open Recent", action: nil, keyEquivalent: "")
            recentMenu.delegate = self
            recent.submenu = recentMenu
            file.addItem(.separator())
            _ = add(file, "Close Window", #selector(NSWindow.performClose(_:)), "w")
        }
        _ = submenu("Edit") { edit in
            _ = add(edit, "Undo", Selector(("undo:")), "z")
            _ = add(edit, "Redo", Selector(("redo:")), "z", [.command, .shift])
            edit.addItem(.separator())
            _ = add(edit, "Cut", #selector(NSText.cut(_:)), "x")
            _ = add(edit, "Copy", #selector(NSText.copy(_:)), "c")
            _ = add(edit, "Paste", #selector(NSText.paste(_:)), "v")
            _ = add(edit, "Select All", #selector(NSText.selectAll(_:)), "a")
        }
        _ = submenu("Capture") { capture in
            capture.delegate = self
            for action in ShortcutAction.allCases where action != .stop {
                if action == .recordRegion { capture.addItem(.separator()) }
                let entry = add(capture, action.name, #selector(runCapture(_:)), target: self)
                entry.tag = action.rawValue
            }
            capture.addItem(.separator())
            let stop = add(capture, "Stop Recording", #selector(stopRecording), target: self)
            stop.tag = ShortcutAction.stop.rawValue
        }
        let window = submenu("Window") { window in
            _ = add(window, "Minimize", #selector(NSWindow.performMiniaturize(_:)), "m")
            _ = add(window, "Zoom", #selector(NSWindow.performZoom(_:)))
        }
        NSApp.windowsMenu = window
        let help = submenu("Help") { help in
            _ = add(help, "SnapShadows Help", #selector(showHelp), "?", target: self)
            _ = add(help, "Keyboard Shortcuts", #selector(showShortcuts), target: self)
        }
        NSApp.helpMenu = help
        NSApp.mainMenu = menu
    }
}

extension AppDelegate: NSMenuDelegate, NSMenuItemValidation {
    func menuNeedsUpdate(_ menu: NSMenu) {
        if menu === recentMenu {
            menu.removeAllItems()
            for url in model.recent {
                let entry = menu.addItem(withTitle: url.lastPathComponent, action: #selector(openRecentItem(_:)),
                                         keyEquivalent: "")
                entry.target = self
                entry.representedObject = url
                entry.image = NSImage(systemSymbolName: url.pathExtension == "mov" ? "film" : "photo",
                                      accessibilityDescription: nil)
            }
            if model.recent.isEmpty {
                menu.addItem(withTitle: "No Recent Captures", action: nil, keyEquivalent: "").isEnabled = false
            }
            return
        }
        // Mirror the live global shortcuts next to each capture command.
        for entry in menu.items {
            guard let action = ShortcutAction(rawValue: entry.tag), entry.action != nil else { continue }
            let shortcut = model.shortcuts.shortcut(action)
            if model.shortcuts.label(action) != nil, let key = shortcut.key.lowercased().first {
                entry.keyEquivalent = String(key)
                entry.keyEquivalentModifierMask = shortcut.modifiers.eventFlags
            } else {
                entry.keyEquivalent = ""
            }
        }
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.action == #selector(runCapture(_:)) { return model.capture.isIdle }
        if menuItem.action == #selector(stopRecording) { return !model.capture.isIdle }
        return true
    }
}
