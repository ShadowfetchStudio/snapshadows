import AppKit
import Observation

@MainActor @Observable
final class Preferences {
    struct Values: Equatable, Codable {
        var folder: URL?
        var delay: CaptureDelay = .none
        var video = RecordingOptions()
        var afterCapture: AfterCapture = .save
        var preview: PreviewStyle = .floating
        var format: ImageFormat = .png
        var filenamePattern = FileNaming.standardPattern
        /// A finished screenshot region drag captures at once. Holding Shift while dragging keeps the outline.
        var captureOnRelease = true

        init() {}

        private enum CodingKeys: String, CodingKey {
            case folder, delay, video, afterCapture, preview, format, filenamePattern, captureOnRelease
            // Written by 0.1.x. Read once so an upgrade keeps the user's choices.
            case copyPNG, showPreview
        }

        /// Every key is optional so that adding a setting never resets the others.
        init(from decoder: any Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            if let location = try? values.decodeIfPresent(URL.self, forKey: .folder), location.isFileURL {
                folder = location
            }
            delay = (try? values.decodeIfPresent(CaptureDelay.self, forKey: .delay)) ?? .none
            video = (try? values.decodeIfPresent(RecordingOptions.self, forKey: .video)) ?? RecordingOptions()
            if let after = try? values.decodeIfPresent(AfterCapture.self, forKey: .afterCapture) {
                afterCapture = after
            } else if (try? values.decodeIfPresent(Bool.self, forKey: .copyPNG)) == true {
                afterCapture = .saveAndCopy
            }
            if let style = try? values.decodeIfPresent(PreviewStyle.self, forKey: .preview) {
                preview = style
            } else if (try? values.decodeIfPresent(Bool.self, forKey: .showPreview)) == false {
                preview = .none
            }
            format = (try? values.decodeIfPresent(ImageFormat.self, forKey: .format)) ?? .png
            filenamePattern = (try? values.decodeIfPresent(String.self, forKey: .filenamePattern))
                ?? FileNaming.standardPattern
            captureOnRelease = (try? values.decodeIfPresent(Bool.self, forKey: .captureOnRelease)) ?? true
        }

        func encode(to encoder: any Encoder) throws {
            var values = encoder.container(keyedBy: CodingKeys.self)
            try values.encodeIfPresent(folder, forKey: .folder)
            try values.encode(delay, forKey: .delay)
            try values.encode(video, forKey: .video)
            try values.encode(afterCapture, forKey: .afterCapture)
            try values.encode(preview, forKey: .preview)
            try values.encode(format, forKey: .format)
            try values.encode(filenamePattern, forKey: .filenamePattern)
            try values.encode(captureOnRelease, forKey: .captureOnRelease)
        }
    }

    private let defaults: any PreferenceStore
    private static let key = "capturePreferences.v1"

    var values: Values {
        didSet {
            if let data = try? JSONEncoder().encode(values) { defaults.set(data, forKey: Self.key) }
        }
    }
    var folder: URL { values.folder ?? MediaStore.defaultFolder }

    init(defaults: any PreferenceStore = UserDefaults.standard) {
        self.defaults = defaults
        self.values = defaults.data(forKey: Self.key).flatMap {
            try? JSONDecoder().decode(Values.self, from: $0)
        } ?? Values()
    }

    func request(_ mode: CaptureMode, _ target: CaptureTarget, repeating region: DisplayRegion? = nil) -> CaptureRequest {
        CaptureRequest(mode: mode, target: target, folder: folder, delay: values.delay, video: values.video,
                       afterCapture: values.afterCapture, preview: values.preview, format: values.format,
                       naming: FileNaming(values.filenamePattern), captureOnRelease: values.captureOnRelease,
                       previousRegion: region)
    }

    func chooseFolder() {
        NSApp.activate()
        let picker = NSOpenPanel()
        picker.canChooseDirectories = true
        picker.canCreateDirectories = true
        picker.canChooseFiles = false
        picker.allowsMultipleSelection = false
        picker.prompt = "Choose Folder"
        picker.title = "Save Captures"
        picker.directoryURL = folder
        if picker.runModal() == .OK, let url = picker.url { values.folder = url }
    }
}
