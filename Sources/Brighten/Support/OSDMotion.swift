import AppKit
import SwiftUI

enum OSDMotion {
    // Static SystemBannerWindow constants, used as an approximation. The modern
    // assertion presenter's timing is not established by this legacy code path.
    static var presentation: Animation? {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            ? nil : .spring(response: 0.48669, dampingFraction: 1, blendDuration: 0)
    }

    static var hover: Animation {
        .spring(response: 0.62832, dampingFraction: 0.73333, blendDuration: 0)
    }
}
