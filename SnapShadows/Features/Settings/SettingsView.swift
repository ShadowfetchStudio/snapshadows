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
            Section("Storage") {
                HStack(spacing: 12) {
                    Image(systemName: "folder.fill")
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(Color.accentColor)
                        .font(.largeTitle)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(preferences.folder.lastPathComponent).fontWeight(.medium).lineLimit(1)
                        Text((preferences.folder.path as NSString).abbreviatingWithTildeInPath)
                            .font(.caption)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .foregroundStyle(.secondary)
                    }.help(preferences.folder.path)
                    Spacer()
                    Button("Choose…") { model.chooseFolder() }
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
                }
                .padding(.vertical, 4)
            }

            Section {
                Picker("After a screenshot", selection: $preferences.values.afterCapture) {
                    ForEach(AfterCapture.allCases, id: \.self) { value in
                        Text(value.label).tag(value)
                    }
                }
                Picker("Show preview", selection: $preferences.values.preview) {
                    ForEach(PreviewStyle.allCases, id: \.self) { style in
                        Text(style.label).tag(style)
                    }
                }
                Picker("Timer", selection: $preferences.values.delay) {
                    ForEach(CaptureDelay.allCases, id: \.self) { delay in
                        Text(delay.label).tag(delay)
                    }
                }
            } header: {
                Text("Capture")
            } footer: {
                Text(preferences.values.afterCapture == .copyOnly
                     ? "Clipboard-only screenshots aren’t saved. Use Save in the preview to keep one. Recordings are always saved."
                     : "Recordings are always saved to the folder above.")
                    .font(.caption).foregroundStyle(.secondary)
            }

            Section {
                Picker("Screenshot format", selection: $preferences.values.format) {
                    ForEach(ImageFormat.allCases.filter(MediaStore.canWrite), id: \.self) { format in
                        Text("\(format.name)  ·  \(format.detail)").tag(format)
                    }
                }
                TextField("File name", text: $preferences.values.filenamePattern, prompt: Text(FileNaming.standardPattern))
                    .accessibilityHint("Use the tokens listed below")
                LabeledContent("Example") {
                    Text(example).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                        .textSelection(.enabled)
                }
            } header: {
                Text("Files")
            } footer: {
                HStack(alignment: .firstTextBaseline) {
                    Text(FileNaming.tokens.map { "\($0.token) \($0.meaning)" }.joined(separator: " · "))
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Button("Reset") { preferences.values.filenamePattern = FileNaming.standardPattern }
                        .controlSize(.small)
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
            Section("Video") {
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
                LabeledContent("Format", value: "H.264  ·  QuickTime movie")
            }
            Section("Pointer") {
                Toggle("Show the pointer", isOn: $preferences.values.video.cursor)
                Toggle("Highlight clicks", isOn: $preferences.values.video.showClicks)
                    .disabled(!preferences.values.video.cursor)
            }
            Section {
                Toggle("System audio", isOn: $preferences.values.video.systemAudio)
                Toggle("Default microphone", isOn: $preferences.values.video.microphone)
            } header: {
                Text("Audio")
            } footer: {
                Text("Both are off by default. SnapShadows never records its own sounds. Make a short test recording before an important session.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                Text("The selected area fits inside the chosen resolution without stretching and is never enlarged. Native keeps the source size up to 4096 × 2304. 60 fps doubles the work for the encoder and the file size for busy content.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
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
                        .disabled(!shortcuts.shortcut(action).enabled)

                        Picker("\(action.name) key", selection: binding(action, \.key)) {
                            ForEach(Shortcut.codes.keys.sorted(), id: \.self) { key in Text(key).tag(key) }
                        }
                        .labelsHidden()
                        .frame(width: 61)
                        .disabled(!shortcuts.shortcut(action).enabled)
                    }
                }
            }
            HStack {
                Text(shortcuts.conflicts.isEmpty
                     ? "Shortcuts work while other apps are active. Keys use US keyboard positions."
                     : "Choose a different combination for each marked shortcut.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 12)
                Button("Restore Defaults") { shortcuts.reset() }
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
            Section("Permissions") {
                row("Screen & System Audio", symbol: "display", granted: permissions.screenAllowed,
                    status: screenStatus,
                    action: permissions.screenAccess == .notRequested ? "Allow…" : "Open Settings…") {
                    if permissions.screenAccess == .notRequested { permissions.requestScreen() }
                    else { permissions.openPrivacy(microphone: false) }
                }
                row("Microphone", symbol: "mic", granted: permissions.microphoneStatus == .authorized,
                    status: permissions.microphoneLabel, action: "Manage…") {
                    permissions.openPrivacy(microphone: true)
                }
            }
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text("To enable capture, select SnapShadows in System Settings → Privacy & Security → Screen & System Audio Recording. Reopen SnapShadows if macOS asks.")
                    Text("Microphone access is requested only when you start a recording with the microphone on.")
                }
                .fixedSize(horizontal: false, vertical: true)
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.vertical, 4)
                HStack {
                    Label("Captures stay on your Mac.", systemImage: "lock")
                    Spacer()
                    Button("Check Again") { permissions.refresh() }
                }
            }
        }
    }

    private var screenStatus: String {
        switch permissions.screenAccess {
        case .allowed: "Allowed"
        case .denied: "Off. Turn it on in System Settings."
        case .notRequested: "Not requested yet"
        }
    }

    private func row(_ title: String, symbol: String, granted: Bool, status: String, action: String,
                     perform: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.title2).frame(width: 28).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).fontWeight(.medium)
                Label(status, systemImage: granted ? "checkmark.circle.fill" : "circle")
                    .font(.caption)
                    .foregroundStyle(granted ? Color.green : Color.secondary)
            }
            Spacer()
            Button(action, action: perform).accessibilityLabel("\(action.replacingOccurrences(of: "…", with: "")) for \(title)")
        }
        .padding(.vertical, 4)
    }
}
