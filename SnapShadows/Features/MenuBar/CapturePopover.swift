import SwiftUI

struct CapturePopover: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 10)
            if model.capture.isIdle {
                ready
            } else {
                CaptureActivity(model: model)
            }
        }
        .frame(width: 358)
        .onChange(of: model.preferences.folder) { model.refreshHistory() }
        .fixedSize(horizontal: false, vertical: true)
        .onExitCommand {
            if model.capture.phase.isCancellable { model.capture.cancel() }
            else { model.actions?.dismissPanel() }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSApplication.shared.applicationIconImage)
                .resizable()
                .interpolation(.high)
                .frame(width: 32, height: 32)
                .accessibilityHidden(true)
            Text("SnapShadows")
                .font(.system(size: 15, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button {
                model.actions?.openSettings(.general)
            } label: {
                Image(systemName: "gearshape")
                    .font(.title3)
                    .frame(width: 30, height: 30)
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            .help("Settings (⌘,)")
            .accessibilityLabel("Settings")
            .keyboardShortcut(",", modifiers: .command)

            Menu {
                Button("About SnapShadows") { model.actions?.showAbout() }
                Button("Keyboard Shortcuts…") { model.actions?.openSettings(.shortcuts) }
                Button("Privacy & Permissions…") { model.actions?.openSettings(.privacy) }
                Divider()
                Button("Open Capture Folder") { model.actions?.openFolder() }
                    .keyboardShortcut("o")
                Divider()
                Button("Quit SnapShadows") { NSApp.terminate(nil) }
                    .keyboardShortcut("q")
            } label: {
                Image(systemName: "ellipsis.circle").font(.title3).frame(width: 30, height: 30)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .foregroundStyle(.secondary)
            .accessibilityLabel("More options")
            .help("More options")
        }
    }

    private var ready: some View {
        VStack(spacing: 0) {
            Picker("Capture mode", selection: $model.mode) {
                ForEach(CaptureMode.allCases, id: \.self) { mode in
                    Text(mode.name).tag(mode)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .controlSize(.large)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity)
            .padding(.bottom, 10)

            if let warning = model.recordingStorageWarning {
                Label(warning, systemImage: "exclamationmark.triangle")
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityElement(children: .combine)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
            }

            if !model.permissions.screenAllowed {
                ScreenAccessCard(permissions: model.permissions)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
            }
            VStack(spacing: 2) {
                ForEach(CaptureTarget.allCases, id: \.self) { target in
                    targetButton(target)
                }
                if let last = model.repeatable {
                    Button {
                        model.start(.region, repeatLast: true)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "arrow.counterclockwise")
                                .frame(width: 28)
                                .accessibilityHidden(true)
                            Text("Repeat Last Region")
                            Spacer()
                            Text("\(last.pixels.description)").foregroundStyle(.secondary).font(.caption)
                        }
                        .font(.callout)
                        .padding(.horizontal, 10)
                        .frame(height: 34)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(HoverRow())
                    .accessibilityLabel("Repeat last region, \(last.pixels.description)")
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 2)

            if model.mode == .recording {
                Divider().padding(.horizontal, 16).padding(.top, 5)
                RecordingQuickSettings(preferences: model.preferences)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 11)
            }
            Divider().padding(.horizontal, 16).padding(.top, model.mode == .screenshot ? 7 : 0)
            QuickPreferences(model: model, preferences: model.preferences)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            if !model.unfinished.isEmpty {
                Divider()
                UnfinishedNotice(model: model)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
            }
            if let latest = model.capture.latest {
                Divider()
                LatestCapture(model: model, media: latest)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
            }
            let older = model.recent.filter { $0 != model.capture.latest?.url }.prefix(4)
            if !older.isEmpty {
                Divider()
                RecentCaptures(model: model, urls: Array(older))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 8)
            }
        }
    }

    private func targetButton(_ target: CaptureTarget) -> some View {
        let shortcut = model.shortcuts.label(mode: model.mode, target: target)
        return Button {
            model.start(target)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: target.symbol)
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(.primary)
                    .frame(width: 24)
                    .accessibilityHidden(true)
                Text(target == .display ? "Entire Display" : target.name)
                    .font(.body.weight(.medium))
                Spacer(minLength: 4)
                if let shortcut {
                    Text(shortcut)
                        .font(.body.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("Shortcut \(shortcut)")
                }
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 40)
            .contentShape(Rectangle())
        }
        .buttonStyle(HoverRow())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(model.mode.verb) \(target.name)")
        .accessibilityValue(shortcut ?? "")
        .accessibilityHint(target.hint)
        .accessibilityIdentifier("capture.\(target.rawValue)")
        .help(target.hint)
    }
}

private struct HoverRow: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Row(configuration: configuration)
    }

    private struct Row: View {
        let configuration: ButtonStyleConfiguration
        @State private var hovered = false
        @Environment(\.accessibilityDifferentiateWithoutColor) var differentiate
        @Environment(\.colorSchemeContrast) var contrast
        var body: some View {
            configuration.label
                .background(Color.accentColor.opacity(configuration.isPressed ? 0.23 : hovered ? 0.12 : 0),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay {
                    if (hovered || configuration.isPressed) && (differentiate || contrast == .increased) {
                        RoundedRectangle(cornerRadius: 10).stroke(.secondary)
                    }
                }
                .onHover { hovered = $0 }
        }
    }
}

private struct QuickPreferences: View {
    let model: AppModel
    @Bindable var preferences: Preferences

    var body: some View {
        HStack(spacing: 8) {
            Menu {
                Picker("Timer", selection: $preferences.values.delay) {
                    ForEach(CaptureDelay.allCases, id: \.self) { value in
                        Text(value.label).tag(value)
                    }
                }.pickerStyle(.inline).labelsHidden()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "timer").accessibilityHidden(true)
                    Text(preferences.values.delay == .none ? "Off" : "\(preferences.values.delay.rawValue) s")
                }
            }
            .fixedSize()
            .accessibilityLabel("Capture timer, \(preferences.values.delay.label)")
            .help("Delay before capturing")
            if model.mode == .screenshot {
                Menu {
                    Picker("After capture", selection: $preferences.values.afterCapture) {
                        ForEach(AfterCapture.allCases, id: \.self) { value in
                            Label(value.label, systemImage: value.symbol).tag(value)
                        }
                    }.pickerStyle(.inline).labelsHidden()
                } label: {
                    Text(preferences.values.afterCapture.shortLabel)
                }
                .fixedSize()
                .accessibilityLabel("After capture, \(preferences.values.afterCapture.label)")
                .help("Save the screenshot, copy it, or both")
            }
            if model.mode == .recording { Spacer(minLength: 0) }
            if model.mode == .recording || preferences.values.afterCapture != .copyOnly {
                Menu {
                    Button("Open in Finder") { model.actions?.openFolder() }
                    Button("Choose Folder…") { model.chooseFolder() }
                    if preferences.values.folder != nil {
                        Button("Use Default Folder") { preferences.values.folder = nil }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "folder").accessibilityHidden(true)
                        Text(preferences.folder.lastPathComponent).lineLimit(1).truncationMode(.middle)
                    }
                }
                .frame(maxWidth: model.mode == .recording ? 216 : .infinity, alignment: .trailing)
                .accessibilityLabel("Save folder, \(preferences.folder.lastPathComponent)")
                .help(preferences.folder.path)
            } else {
                Spacer(minLength: 0)
                Text("Temporary file").foregroundStyle(.secondary).font(.callout)
                    .help("macOS may keep a temporary copy until it clears the folder.")
            }
        }
        .controlSize(.regular)
        .menuStyle(.button)
        .buttonStyle(.bordered)
    }
}

private struct RecordingQuickSettings: View {
    @Bindable var preferences: Preferences

    var body: some View {
        VStack(spacing: 11) {
            HStack {
                HStack(spacing: 5) {
                    Image(systemName: "video").accessibilityHidden(true)
                    Text("Video").fontWeight(.medium)
                    Text("(Preview)").foregroundStyle(.secondary).font(.callout)
                }
                .help("Recording is in preview. Test your audio setup before a long session.")
                Spacer()
                Picker("Video size", selection: $preferences.values.video.preset) {
                    ForEach(VideoPreset.allCases, id: \.self) { size in
                        Text(size.label).tag(size)
                    }
                }
                .labelsHidden()
                .fixedSize()
                .help("Maximum video size")
                Picker("Frame rate", selection: $preferences.values.video.frameRate) {
                    ForEach(FrameRate.allCases, id: \.self) { rate in
                        Text(rate.label).tag(rate)
                    }
                }
                .labelsHidden()
                .fixedSize()
                .help("Frame rate")
            }
            HStack(spacing: 9) {
                soundToggle("System", accessibility: "System audio",
                            icon: preferences.values.video.systemAudio ? "speaker.wave.2" : "speaker.slash",
                            value: $preferences.values.video.systemAudio)
                soundToggle("Mic", accessibility: "Microphone",
                            icon: preferences.values.video.microphone ? "mic" : "mic.slash",
                            value: $preferences.values.video.microphone)
                soundToggle("Cursor", accessibility: "Show pointer",
                            icon: "cursorarrow",
                            value: $preferences.values.video.cursor)
            }
        }
        .font(.callout)
    }

    private func soundToggle(_ name: String, accessibility: String, icon: String, value: Binding<Bool>) -> some View {
        Toggle(isOn: value) {
            Label(name, systemImage: icon)
                .labelStyle(.titleAndIcon)
                .frame(maxWidth: .infinity)
        }
        .toggleStyle(.button)
        .controlSize(.regular)
        .accessibilityLabel(accessibility)
    }
}

/// Interrupted sessions can leave staged files behind. Point to them without deleting anything.
private struct UnfinishedNotice: View {
    let model: AppModel

    var body: some View {
        let count = model.unfinished.count
        let hasMovies = model.unfinished.contains { $0.pathExtension.lowercased() == "mov" }
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle")
                .font(.title3)
                .foregroundStyle(.orange)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(count == 1 ? "1 unfinished capture" : "\(count) unfinished captures")
                    .font(.callout.weight(.medium))
                Text("Check the files before using them.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            if hasMovies {
                Button("Recover") { model.recoverUnfinished() }
                    .controlSize(.small)
                    .help("Keep any playable recordings without deleting other files")
                    .accessibilityIdentifier("unfinished.recover")
            }
            Button("Show") { model.revealUnfinished() }
                .controlSize(.small)
                .help("Show unfinished files in Finder")
                .accessibilityLabel("Show unfinished files in Finder")
                .accessibilityIdentifier("unfinished.reveal")
        }
    }
}

private struct LatestCapture: View {
    let model: AppModel
    let media: CapturedMedia

    var body: some View {
        HStack(spacing: 12) {
            Button { model.actions?.openPreview(media) } label: {
                HStack(spacing: 9) {
                    Image(systemName: media.isImage ? "photo" : "film")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Last \(media.isImage ? "screenshot" : "recording")\(media.isSaved ? "" : " · temporary")")
                            .font(.callout.weight(.medium))
                        Text("\(media.pixels.description)  ·  \(media.sizeText)").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Open in the preview window")
            .accessibilityHint("Opens in the preview window")
            Spacer(minLength: 0)
            if media.isImage {
                Button { model.actions?.copy(media) } label: { Image(systemName: "doc.on.doc").frame(width: 24, height: 24) }
                    .help("Copy image").accessibilityLabel("Copy image")
            }
            if media.isSaved {
                Button { model.actions?.reveal(media) } label: { Image(systemName: "folder").frame(width: 24, height: 24) }
                    .help("Show in Finder").accessibilityLabel("Show in Finder")
            } else {
                Button { model.actions?.save(media) } label: {
                    Image(systemName: "square.and.arrow.down").frame(width: 24, height: 24)
                }
                .help("Save to the capture folder").accessibilityLabel("Save to the capture folder")
            }
        }
        .buttonStyle(.borderless)
    }
}

private struct CaptureActivity: View {
    let model: AppModel
    private var capture: CaptureCoordinator { model.capture }

    var body: some View {
        VStack(spacing: 14) {
            Divider()
            if capture.phase == .recording {
                HStack(spacing: 8) {
                    Circle().fill(.red).frame(width: 9, height: 9).accessibilityHidden(true)
                    Text(capture.progress.clock)
                        .font(.largeTitle.weight(.medium)).monospacedDigit()
                        .accessibilityLabel("Recording time \(capture.progress.clock)")
                }
                if capture.progress.isStalled {
                    Label("No progress reported for 12 seconds. Check the source or stop and review the file.",
                          systemImage: "exclamationmark.triangle")
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("recording.progressWarning")
                }
                if let pixels = capture.outputPixels, let options = capture.request?.video {
                    VStack(spacing: 4) {
                        Text("\(pixels.description)  ·  \(options.frameRate.label) max  ·  \(capture.progress.sizeText)")
                        Text(options.soundLabel)
                    }
                    .font(.callout).foregroundStyle(.secondary)
                }
            } else {
                HStack(spacing: 9) {
                    if case .countdown = capture.phase {
                        Image(systemName: "timer")
                    } else {
                        ProgressView().controlSize(.small)
                    }
                    Text(capture.phase.label).font(.headline)
                }
            }
            if capture.canStop {
                Button {
                    capture.stop()
                } label: {
                    Label("Stop Recording", systemImage: "stop.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.red)
                .controlSize(.large)
                .accessibilityIdentifier("recording.stop")
            } else if capture.phase.isCancellable {
                Button("Cancel") { capture.cancel() }.keyboardShortcut(.cancelAction)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 18)
    }
}

/// Explains why screen access is needed and gives the one next step for the current state.
private struct ScreenAccessCard: View {
    let permissions: Permissions

    var body: some View {
        let denied = permissions.screenAccess == .denied
        VStack(alignment: .leading, spacing: 8) {
            Label {
                Text(denied ? "Screen access is off" : "Allow screen access")
                    .font(.callout.weight(.semibold))
            } icon: {
                Image(systemName: "lock.shield").foregroundStyle(Color.accentColor)
            }
            Text(denied
                 ? "Enable SnapShadows in Screen & System Audio Recording. You can still capture a window."
                 : "Regions and displays need screen access. You can choose a window without it.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                if denied {
                    Button("Open System Settings") { permissions.openPrivacy(microphone: false) }
                        .accessibilityIdentifier("permission.openSettings")
                } else {
                    Button("Allow…") { permissions.requestScreen() }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("permission.request")
                }
                Button("Check Again") { permissions.refresh() }
            }
            .controlSize(.regular)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(nsColor: .quaternaryLabelColor).opacity(0.45), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .contain)
    }
}

/// Recent files in the save folder, so earlier captures are one click away.
private struct RecentCaptures: View {
    let model: AppModel
    let urls: [URL]

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text("Recent").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Show All") { model.actions?.openFolder() }
                    .buttonStyle(.borderless)
                    .font(.subheadline)
                    .help("Open the capture folder")
            }
            .padding(.horizontal, 8)
            ForEach(urls, id: \.self) { url in
                Button { model.actions?.openRecent(url) } label: {
                    HStack(spacing: 10) {
                        Image(systemName: url.pathExtension.lowercased() == "mov" ? "film" : "photo")
                            .foregroundStyle(.secondary)
                            .frame(width: 20)
                            .accessibilityHidden(true)
                        Text(url.deletingPathExtension().lastPathComponent)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Spacer(minLength: 0)
                    }
                    .font(.callout)
                    .padding(.horizontal, 8)
                    .frame(height: 30)
                    .contentShape(Rectangle())
                }
                .buttonStyle(HoverRow())
                .help(url.lastPathComponent)
                .accessibilityLabel("Open \(url.lastPathComponent)")
                .contextMenu {
                    Button("Open") { model.actions?.openRecent(url) }
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                }
            }
        }
    }
}
