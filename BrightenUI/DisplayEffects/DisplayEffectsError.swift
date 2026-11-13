import BrightenCore
import Foundation

enum DisplayEffectsError: LocalizedError {
    case invalidInput
    case displayChanged
    case unavailable(String)
    case ownershipConflict(String)
    case coreGraphics(String, Int32)

    var errorDescription: String? {
        switch self {
        case .invalidInput: L10n.text("The display effect contains an invalid value or overlapping layers.")
        case .displayChanged: L10n.text("The display disconnected or its identity changed; stale effects were discarded.")
        case .unavailable(let reason), .ownershipConflict(let reason): reason
        case .coreGraphics(let operation, let code): L10n.text("%@ failed (CoreGraphics %d).", operation, code)
        }
    }
}
