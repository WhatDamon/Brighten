import BrightenCore
import Foundation
import Observation

@MainActor
@Observable
final class OSDAppearancePreferences {
    static let key = "osd.style"
    static var systemSupportsLiquidGlass: Bool {
        if #available(macOS 26.0, *) { return true }
        return false
    }

    let supportsLiquidGlass: Bool
    private var selection: OSDAppearance
    var appearance: OSDAppearance {
        get { selection }
        set {
            guard isAvailable(newValue), selection != newValue else { return }
            selection = newValue
            defaults.set(newValue.rawValue, forKey: Self.key)
            onChange?()
        }
    }
    @ObservationIgnored var onChange: (@MainActor () -> Void)?
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard,
         supportsLiquidGlass: Bool? = nil,
         operatingSystemVersion: OperatingSystemVersion = ProcessInfo.processInfo.operatingSystemVersion) {
        self.defaults = defaults
        let supportsLiquidGlass = supportsLiquidGlass ?? (operatingSystemVersion.majorVersion >= 26)
        self.supportsLiquidGlass = supportsLiquidGlass
        let usesModernDefault = operatingSystemVersion.majorVersion > 27
            || (operatingSystemVersion.majorVersion == 27 && operatingSystemVersion.minorVersion >= 2)
        let defaultAppearance: OSDAppearance = supportsLiquidGlass
            ? (usesModernDefault ? .system : .tahoe) : .traditional
        // Resolve the default each launch without persisting it, so an OS
        // upgrade can change it while explicit saved selections stay intact.
        let saved = defaults.string(forKey: Self.key).flatMap(OSDAppearance.init(rawValue:)) ?? defaultAppearance
        // Keep the saved preference intact when this OS cannot render it.
        selection = saved.requiresLiquidGlass && !supportsLiquidGlass ? .traditional : saved
    }

    func isAvailable(_ appearance: OSDAppearance) -> Bool {
        supportsLiquidGlass || !appearance.requiresLiquidGlass
    }
}
