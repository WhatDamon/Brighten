import Foundation

public final class BrightnessPreferencesStore {
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    public func load(uuid: String?) -> BrightnessPreferences {
        guard let uuid, !uuid.isEmpty,
              let data = defaults.data(forKey: "brightness.preferences.\(uuid)"),
              var value = try? JSONDecoder().decode(BrightnessPreferences.self, from: data) else { return .init() }
        value.curve = value.curveExponent
        return value
    }

    public func save(_ preferences: BrightnessPreferences, uuid: String?) throws {
        guard let uuid, !uuid.isEmpty else { return }
        var value = preferences
        value.curve = value.curveExponent
        defaults.set(try JSONEncoder().encode(value), forKey: "brightness.preferences.\(uuid)")
    }
}
