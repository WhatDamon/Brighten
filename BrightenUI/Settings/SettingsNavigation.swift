import BrightenCore
import Observation

/// Shared selection for the SwiftUI page and the older AppKit settings toolbar.
enum SettingsPage: String, CaseIterable {
    case general, displays, about

    var title: String {
        switch self {
        case .general: L10n.text("General")
        case .displays: L10n.text("Displays")
        case .about: L10n.text("About")
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .displays: "display"
        case .about: "info.circle"
        }
    }
}

@MainActor
@Observable
final class SettingsNavigation {
    private(set) var selection: SettingsPage = .general

    func select(_ page: SettingsPage) { selection = page }
}
