import Foundation

@MainActor
protocol PreferenceStore: AnyObject {
    func data(forKey defaultName: String) -> Data?
    func bool(forKey defaultName: String) -> Bool
    func set(_ value: Any?, forKey defaultName: String)
}

extension UserDefaults: PreferenceStore {}

/// Isolated in-memory store used when running under XCTest so the test host
/// never reads or modifies the user's real preference domain.
@MainActor
final class EphemeralPreferences: PreferenceStore {
    private var values: [String: Any] = [:]
    func data(forKey defaultName: String) -> Data? { values[defaultName] as? Data }
    func bool(forKey defaultName: String) -> Bool { values[defaultName] as? Bool ?? false }
    func set(_ value: Any?, forKey defaultName: String) { values[defaultName] = value }
}
