import SwiftUI

struct CapturePopover: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.horizontal, 16)
                .padding(.top, 15)
                .padding(.bottom, 14)
            if model.capture.isIdle {
                ready
            } else {
                CaptureActivity(model: model)
            }
        }
        .frame(width: 358)
        .onChange(of: model.preferences.folder) { model.scanUnfinished() }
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
                .frame(width: 34, height: 34)
                .accessibilityHidden(true)
            Text("SnapShadows")
                .font(.system(size: 17, weight: .semibold))
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button {
                model.actions?.openSettings(.general)
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 16))
                    .frame(width: 24, height: 26)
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
                Divider()
                Button("Quit SnapShadows") { NSApp.terminate(nil) }
                    .keyboardShortcut("q")
            } label: {
                Image(systemName: "ellipsis.circle").font(.system(size: 16)).frame(width: 24, height: 26)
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
                    Label(mode.name, systemImage: mode.symbol).tag(mode)
                }
            }
            .labelsHidden()
            .labelStyle(.titleAndIcon)
            .pickerStyle(.segmented)
            .controlSize(.large)
            .padding(.horizontal, 16)
            .padding(.bottom, 9)

            if !model.permissions.screenAllowed {
                Button {
                    model.actions?.openSettings(.privacy)
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "lock.shield")
                        Text("Set up screen access").font(.callout.weight(.medium))
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption)
                    }
                    .foregroundStyle(Color.accentColor)
                    .padding(.vertical, 9)
                    .padding(.horizontal, 12)
                    .background(Color.accentColor.opacity(0.09), in: RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 16)
                .padding(.vertical, 3)
            }
            VStack(spacing: 1) {
                ForEach(CaptureTarget.allCases, id: \.self) { target in
                    targetButton(target)
                }
                if let last = model.repeatable {
                    Button {
                        model.start(.region, repeatLast: true)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "arrow.counterclockwise")
                                .frame(width: 27)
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
            Divider().padding(.top, model.mode == .screenshot ? 7 : 0)
            QuickPreferences(model: model, preferences: model.preferences)
                .padding(.horizontal, 17)
                .padding(.vertical, 13)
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
                    .padding(.vertical, 13)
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
                    .font(.system(size: 20, weight: .regular))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 28)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    Text("\(model.mode.verb) \(target.name)")
                        .font(.system(size: 14, weight: .medium))
                    Text(target.hint)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }

                Spacer()
                if let shortcut {
                    Text(shortcut)
                        .font(.system(size: 13, weight: .regular, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                } else {
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 11)
            .frame(height: 55)
            .contentShape(Rectangle())
        }
        .buttonStyle(HoverRow())
        .accessibilityElement(children: .combine)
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
        var body: some View {
            configuration.label
                .background(.primary.opacity(configuration.isPressed ? 0.12 : hovered ? 0.065 : 0),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay {
                    if hovered && differentiate {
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
        HStack(spacing: 12) {
            Menu {
                Picker("Timer", selection: $preferences.values.delay) {
                    ForEach(CaptureDelay.allCases, id: \.self) { value in
                        Text(value.label).tag(value)
                    }
                }.pickerStyle(.inline).labelsHidden()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "timer")
                    Text(preferences.values.delay == .none ? "No delay" : preferences.values.delay.label)
                    Image(systemName: "chevron.down").font(.caption2)
                }
            }
            .fixedSize()
            .accessibilityLabel("Capture timer, \(preferences.values.delay.label)")
            Spacer(minLength: 4)
            Menu {
                Button("Open in Finder") { model.actions?.openFolder() }
                Button("Choose Folder…") { model.chooseFolder() }
                if preferences.values.folder != nil {
                    Button("Use Default Folder") { preferences.values.folder = nil }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "folder")
                    Text(preferences.folder.lastPathComponent).lineLimit(1).truncationMode(.middle)
                    Image(systemName: "chevron.down").font(.caption2)
                }
                .frame(maxWidth: 168, alignment: .trailing)
            }
            .accessibilityLabel("Save folder, \(preferences.folder.lastPathComponent)")
            .help(preferences.folder.path)
        }
        .font(.callout)
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .foregroundStyle(.secondary)
    }
}

private struct RecordingQuickSettings: View {
    @Bindable var preferences: Preferences

    var body: some View {
        VStack(spacing: 11) {
            HStack {
                HStack(spacing: 5) {
                    Image(systemName: "video")
                    Text("Recording preview").fontWeight(.medium)
                }
                .help("Recording is in preview. Test your audio setup before a long session.")
                Spacer()
                Picker("Video size", selection: $preferences.values.video.preset) {
                    ForEach(VideoPreset.allCases, id: \.self) { size in
                        Text(size.label + " · 30 fps").tag(size)
                    }
                }
                .labelsHidden()
                .fixedSize()
            }
            HStack(spacing: 9) {
                soundToggle("System", icon: preferences.values.video.systemAudio ? "speaker.wave.2" : "speaker.slash",
                            value: $preferences.values.video.systemAudio)
                soundToggle("Mic", icon: preferences.values.video.microphone ? "mic" : "mic.slash",
                            value: $preferences.values.video.microphone)
                soundToggle("Cursor", icon: "cursorarrow",
                            value: $preferences.values.video.cursor)
            }
        }
        .font(.callout)
    }

    private func soundToggle(_ name: String, icon: String, value: Binding<Bool>) -> some View {
        Toggle(isOn: value) {
            Label(name, systemImage: icon)
                .labelStyle(.titleAndIcon)
                .frame(maxWidth: .infinity)
        }
        .toggleStyle(.button)
        .controlSize(.regular)
        .accessibilityLabel(name)
    }
}

/// Interrupted sessions can leave staged files behind. Point to them without deleting anything.
private struct UnfinishedNotice: View {
    let model: AppModel

    var body: some View {
        let count = model.unfinished.count
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle")
                .font(.title3)
                .foregroundStyle(.orange)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(count == 1 ? "1 unfinished capture" : "\(count) unfinished captures")
                    .font(.callout.weight(.medium))
                Text("Left by an interrupted session. It may be incomplete.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            Button("Show in Finder") { model.revealUnfinished() }
                .controlSize(.small)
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
                        Text("Last \(media.isImage ? "screenshot" : "recording")").font(.callout.weight(.medium))
                        Text("\(media.pixels.description)  ·  \(media.sizeText)").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Spacer(minLength: 0)
            if media.isImage {
                Button { model.actions?.copy(media) } label: { Image(systemName: "doc.on.doc") }
                    .help("Copy image").accessibilityLabel("Copy image")
            }
            Button { model.actions?.reveal(media) } label: { Image(systemName: "folder") }
                .help("Show in Finder").accessibilityLabel("Show in Finder")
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
                        .font(.system(size: 32, weight: .medium, design: .rounded)).monospacedDigit()
                        .accessibilityLabel("Recording time \(capture.progress.clock)")
                }
                if let pixels = capture.outputPixels, let options = capture.request?.video {
                    VStack(spacing: 4) {
                        Text("\(pixels.description)  ·  30 fps max  ·  \(capture.progress.sizeText)")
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
