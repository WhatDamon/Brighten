import BrightenCore
import Foundation
import Observation

@MainActor
@Observable
final class OSDAppearancePreferences {
    static let key = "osd.style"
    var appearance: OSDAppearance {
        didSet {
            guard oldValue != appearance else { return }
            defaults.set(appearance.rawValue, forKey: Self.key)
            onChange?()
        }
    }
    @ObservationIgnored var onChange: (@MainActor () -> Void)?
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        appearance = defaults.string(forKey: Self.key).flatMap(OSDAppearance.init(rawValue:)) ?? .system
    }
}
