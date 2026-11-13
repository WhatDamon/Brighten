import AppKit

/// Borderless surfaces must never become input targets, including when ordered
/// above fullscreen applications at the shielding level.
@MainActor
final class DisplayEffectsPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
