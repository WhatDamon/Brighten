import BrightenCore
import Foundation

enum BrightnessControlError: LocalizedError {
    case cleanup(String, String)
    case unknownHDRMode

    var errorDescription: String? {
        switch self {
        case .cleanup(let operation, let cleanup): L10n.text("%@ Output restoration failed: %@", operation, cleanup)
        case .unknownHDRMode: L10n.text("The display HDR mode could not be confirmed. Brightness writes are paused. Restore display settings or read the brightness again.")
        }
    }
}
