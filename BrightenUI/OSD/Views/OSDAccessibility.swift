import BrightenCore
import SwiftUI

/// A stable adjustable element remains available while the visual slider is hidden.
struct OSDAccessibility: ViewModifier {
    let presentation: OSDPresentation
    let onFocusChange: @MainActor @Sendable (Bool) -> Void
    let onAdjustment: @MainActor @Sendable (AccessibilityAdjustmentDirection) -> Void
    @AccessibilityFocusState private var isFocused: Bool

    func body(content: Content) -> some View {
        content
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(L10n.text("Display brightness"))
            .accessibilityValue(presentation.accessibilityValue)
            .accessibilityAdjustableAction(onAdjustment)
            .accessibilityFocused($isFocused)
            .onChange(of: isFocused) { _, focused in onFocusChange(focused) }
    }
}
