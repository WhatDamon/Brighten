import AppKit
import SwiftUI

final class OSDHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class OSDPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    // SystemBannerWindow keeps its glass active without taking keyboard focus.
    @objc(_hasActiveAppearance) private func osdHasActiveAppearance() -> Bool { true }
    @objc(_hasActiveControls) private func osdHasActiveControls() -> Bool { true }
    @objc(hasKeyAppearance) private func osdHasKeyAppearance() -> Bool { true }
}
