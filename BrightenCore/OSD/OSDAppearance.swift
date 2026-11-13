import Foundation

public enum OSDAppearance: String, CaseIterable, Sendable {
    case system
    case tahoe
    case traditional
    case traditionalGlass
    case legacy

    public var requiresLiquidGlass: Bool {
        switch self {
        case .system, .tahoe, .traditionalGlass: true
        case .traditional, .legacy: false
        }
    }
}
