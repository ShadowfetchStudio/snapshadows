import SwiftUI

struct SettingsView: View {
    static let size = CGSize(width: 560, height: 480)
    let model: AppModel

    var body: some View {
        Group {
            switch model.settingsSection {
            case .general: GeneralSettings(model: model, preferences: model.preferences)
            case .recording: RecordingSettings(preferences: model.preferences)
            case .shortcuts: ShortcutSettings(shortcuts: model.shortcuts)
            case .privacy: PrivacySettings(permissions: model.permissions)
            }
        }
        .formStyle(.grouped)
        .frame(width: SettingsView.size.width, height: SettingsView.size.height)
    }
}

private struct GeneralSettings: View {
    let model: AppModel
    @Bindable var preferences: Preferences

    var body: some View {
        Form {
            Section("Save location") {
                HStack(spacing: 12) {
                    Image(systemName: "folder.fill")
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(Color.accentColor)
                        .font(.title)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(preferences.folder.lastPathComponent).fontWeight(.medium)
                            .lineLimit(1).truncationMode(.middle)
                        Text((preferences.folder.path as NSString).abbreviatingWithTildeInPath)
                            .font(.caption)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .foregroundStyle(.secondary)
                    }.help(preferences.folder.path)
                    Spacer()
                    Button("Choose…") { model.chooseFolder() }
                        .fixedSize()
                        .accessibilityLabel("Choose capture folder")
                    Menu {
                        Button("Open in Finder") { model.actions?.openFolder() }
                        Button("Use Default Folder") { preferences.values.folder = nil }
                            .disabled(preferences.values.folder == nil)
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .menuIndicator(.hidden)
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .accessibilityLabel("Folder options")
                    .help("Open the folder in Finder or restore the default location")
                }
                .padding(.vertical, 4)
            }

            Section {
                Picker("After a screenshot", selection: $preferences.values.afterCapture) {
                    ForEach(AfterCapture.allCases, id: \.self) { value in
                        Text(value.label).tag(value)
                    }
                }
                Picker("Preview", selection: $preferences.values.preview) {
                    ForEach(PreviewStyle.allCases, id: \.self) { style in
                        Text(style.label).tag(style)
                    }
                }
                Picker("Capture delay", selection: $preferences.values.delay) {
                    ForEach(CaptureDelay.allCases, id: \.self) { delay in
                        Text(delay.label).tag(delay)
                    }
                }
                Toggle("Capture when I release the mouse", isOn: $preferences.values.captureOnRelease)
                    .help("Screenshot regions are taken as soon as you finish dragging. Hold Shift while dragging to adjust the region first. Recordings always wait for Record.")
            } header: {
                Text("Capture")
            } footer: {
                Text(preferences.values.afterCapture == .copyOnly
                     ? "Clipboard screenshots also use temporary files on disk. macOS decides when to clear them. Recordings always go to the selected folder."
                     : "Recordings always go to the selected folder.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section {
                Picker("Screenshot format", selection: $preferences.values.format) {
                    ForEach(ImageFormat.allCases.filter(MediaStore.canWrite), id: \.self) { format in
                        Text("\(format.name)  ·  \(format.detail)").tag(format)
                    }
                }
                TextField("File name pattern", text: $preferences.values.filenamePattern, prompt: Text(FileNaming.standardPattern))
                    .accessibilityHint("Use the tokens listed below")
                LabeledContent("Example") {
                    let filename = example
                    Text(filename)
                        .monospacedDigit()
                        .lineLimit(1).truncationMode(.middle)
                        .textSelection(.enabled)
                        .help(filename)
                }
            } header: {
                Text("Files")
            } footer: {
                HStack(alignment: .firstTextBaseline) {
                    Text(FileNaming.tokens.map { "\($0.token) \($0.meaning)" }.joined(separator: " · "))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Button("Reset Name") { preferences.values.filenamePattern = FileNaming.standardPattern }
                        .fixedSize()
                        .accessibilityLabel("Reset file name pattern")
                        .disabled(preferences.values.filenamePattern == FileNaming.standardPattern)
                }
                .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private var example: String {
        FileNaming(preferences.values.filenamePattern).baseName(mode: .screenshot, target: .region, date: Date())
            + "." + preferences.values.format.fileExtension
    }
}

private struct RecordingSettings: View {
    @Bindable var preferences: Preferences

    var body: some View {
        Form {
            Section {
                Picker("Resolution", selection: $preferences.values.video.preset) {
                    ForEach(VideoPreset.allCases, id: \.self) { preset in
                        Text("\(preset.label)  ·  \(preset.detail)").tag(preset)
                    }
                }
                Picker("Frame rate", selection: $preferences.values.video.frameRate) {
                    ForEach(FrameRate.allCases, id: \.self) { rate in
                        Text(rate.label).tag(rate)
                    }
                }
                LabeledContent("Format", value: "QuickTime movie (H.264)")
            } header: {
                Text("Video")
            } footer: {
                Text("Native fits within 4096 × 2304. Video keeps its proportions and never scales up. At 60 fps, files can be larger.")
                    .fixedSize(horizontal: false, vertical: true)
            }

            Section("Pointer") {
                Toggle("Show pointer", isOn: $preferences.values.video.cursor)
                Toggle("Highlight clicks", isOn: $preferences.values.video.showClicks)
                    .disabled(!preferences.values.video.cursor)
                    .help("Show the pointer to highlight clicks in recordings")
            }

            Section {
                Toggle("Record system audio", isOn: $preferences.values.video.systemAudio)
                Toggle("Record default microphone", isOn: $preferences.values.video.microphone)
            } header: {
                Text("Audio")
            } footer: {
                Text("System audio excludes sounds from SnapShadows.")
            }
        }
        .toggleStyle(.switch)
    }
}

private struct ShortcutSettings: View {
    let shortcuts: Shortcuts

    var body: some View {
        Form {
            Section {
                ForEach(ShortcutAction.allCases, id: \.self) { action in
                    HStack(spacing: 10) {
                        Toggle(action.name, isOn: binding(action, \.enabled))
                            .toggleStyle(.checkbox)
                        Spacer()
                        if shortcuts.conflicts.contains(action) {
                            Label(conflictText(action), systemImage: "exclamationmark.triangle.fill")
                                .labelStyle(.iconOnly)
                                .foregroundStyle(.orange)
                                .help(conflictText(action))
                                .accessibilityLabel(conflictText(action))
                        }
                        Picker("\(action.name) modifiers", selection: binding(action, \.modifiers)) {
                            ForEach(Shortcut.Modifiers.allCases, id: \.self) { item in
                                Text(item.rawValue).accessibilityLabel(item.name).tag(item)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 87)
                        .help(shortcuts.shortcut(action).modifiers.name)
                        .disabled(!shortcuts.shortcut(action).enabled)

                        Picker("\(action.name) key", selection: binding(action, \.key)) {
                            ForEach(Shortcut.codes.keys.sorted(), id: \.self) { key in Text(key).tag(key) }
                        }
                        .labelsHidden()
                        .frame(width: 61)
                        .disabled(!shortcuts.shortcut(action).enabled)
                    }
                }
            } header: {
                HStack(spacing: 10) {
                    Text("Action")
                    Spacer()
                    Text("Modifiers").frame(width: 87)
                    Text("Key").frame(width: 61)
                }
            }
            HStack {
                Text(shortcuts.conflicts.isEmpty
                     ? "Shortcuts work across apps and use U.S. key positions."
                     : "Choose a different combination for each marked shortcut.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 12)
                Button("Restore Defaults") { shortcuts.reset() }
                    .accessibilityLabel("Restore default shortcuts")
            }
        }
    }

    private func conflictText(_ action: ShortcutAction) -> String {
        if let other = shortcuts.duplicate(of: action) { return "Also assigned to \(other.name). Choose a different key." }
        return "Another app or macOS is already using this combination."
    }

    private func binding<Value>(_ action: ShortcutAction, _ keyPath: WritableKeyPath<Shortcut, Value>) -> Binding<Value> {
        Binding(get: { shortcuts.shortcut(action)[keyPath: keyPath] }, set: { newValue in
            var edited = shortcuts.shortcut(action)
            edited[keyPath: keyPath] = newValue
            shortcuts.change(action, to: edited)
        })
    }
}

private struct PrivacySettings: View {
    let permissions: Permissions

    var body: some View {
        Form {
            Section {
                row("Screen & System Audio", symbol: "display", granted: permissions.screenAllowed,
                    status: screenStatus,
                    action: permissions.screenAccess == .notRequested ? "Allow…" : "Open Settings…") {
                    if permissions.screenAccess == .notRequested { permissions.requestScreen() }
                    else { permissions.openPrivacy(microphone: false) }
                }
            } header: {
                Text("Screen capture")
            } footer: {
                if !permissions.screenAllowed {
                    Text("In System Settings, go to Privacy & Security → Screen & System Audio Recording. Turn on SnapShadows and reopen it if prompted.")
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Section {
                row("Microphone", symbol: "mic", granted: permissions.microphoneStatus == .authorized,
                    status: permissions.microphoneLabel, action: "Open Settings…") {
                    permissions.openPrivacy(microphone: true)
                }
            } header: {
                Text("Optional access")
            } footer: {
                Text("SnapShadows asks for access when you first record with the microphone on.")
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Label("SnapShadows doesn’t upload captures.", systemImage: "lock")
                Spacer()
                Button("Check Again") { permissions.refresh() }
                    .accessibilityLabel("Check permissions again")
            }
        }
    }

    private var screenStatus: String {
        switch permissions.screenAccess {
        case .allowed: "Allowed"
        case .denied: "Denied"
        case .notRequested: "Not requested"
        }
    }

    private func row(_ title: String, symbol: String, granted: Bool, status: String, action: String,
                     perform: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.title2).frame(width: 28).foregroundStyle(.secondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).fontWeight(.medium)
                HStack(spacing: 4) {
                    Image(systemName: granted ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(granted ? Color.green : Color.secondary)
                        .accessibilityHidden(true)
                    Text(status).foregroundStyle(.secondary)
                }
                .font(.callout)
            }
            .accessibilityElement(children: .combine)
            Spacer()
            Button(action, action: perform).accessibilityLabel("\(action.replacingOccurrences(of: "…", with: "")) for \(title)")
        }
        .padding(.vertical, 4)
    }
}
