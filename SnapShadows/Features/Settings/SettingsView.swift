import SwiftUI

struct SettingsView: View {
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
        .frame(width: 548, height: 418)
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
                        .font(.system(size: 30))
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

            Section("Capture") {
                Picker("Timer", selection: $preferences.values.delay) {
                    ForEach(CaptureDelay.allCases, id: \.self) { delay in
                        Text(delay.label).tag(delay)
                    }
                }
                Toggle("Copy screenshots to the clipboard", isOn: $preferences.values.copyPNG)
                Toggle("Open a preview after saving", isOn: $preferences.values.showPreview)
            }

            Section {
                Label {
                    Text("Screenshots use the full pixel resolution of the selected area. Changing the recording size won’t affect them.")
                        .fixedSize(horizontal: false, vertical: true)
                } icon: { Image(systemName: "info.circle") }
                .font(.callout)
                .foregroundStyle(.secondary)
            }
        }
    }
}

private struct RecordingSettings: View {
    @Bindable var preferences: Preferences

    var body: some View {
        Form {
            Section("Video") {
                Picker("Maximum size", selection: $preferences.values.video.preset) {
                    ForEach(VideoPreset.allCases, id: \.self) { preset in
                        Text("\(preset.label)  ·  \(preset.bounds.description)").tag(preset)
                    }
                }
                LabeledContent("Format", value: "H.264  ·  MOV  ·  Up to 30 fps")
                Toggle("Show the pointer", isOn: $preferences.values.video.cursor)
            }
            Section("Audio") {
                Toggle("System audio", isOn: $preferences.values.video.systemAudio)
                Toggle("Default microphone", isOn: $preferences.values.video.microphone)
            }
            Section {
                VStack(alignment: .leading, spacing: 5) {
                    Label("Recording is in preview", systemImage: "video").fontWeight(.medium)
                    Text("The selected area fits inside the maximum size without stretching. Audio is off by default. Make a short recording to check your inputs before an important session.")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .font(.callout)
                .padding(.vertical, 2)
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
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                                .accessibilityLabel("Shortcut unavailable")
                                .help("This combination is already assigned or reserved.")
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
                    status: permissions.screenAllowed ? "Allowed" : "Access needed",
                    action: permissions.screenAllowed ? "Manage…" : "Set Up…") {
                    if permissions.screenAllowed { permissions.openPrivacy(microphone: false) }
                    else { permissions.requestScreen() }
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
            Button(action, action: perform).accessibilityLabel("\(action) \(title)")
        }
        .padding(.vertical, 4)
    }
}
