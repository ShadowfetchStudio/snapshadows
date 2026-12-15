import AppKit
import Observation

@MainActor @Observable
final class Preferences {
    struct Values: Equatable, Codable {
        var folder: URL?
        var delay: CaptureDelay = .none
        var video = RecordingOptions()
        var copyPNG = false
        var showPreview = true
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
                       copyPNG: values.copyPNG, preview: values.showPreview, previousRegion: region)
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
