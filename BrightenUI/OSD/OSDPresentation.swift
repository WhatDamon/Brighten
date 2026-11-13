import BrightenCore
import Observation
import CoreGraphics
import Foundation

@MainActor
@Observable
final class OSDPresentation {
    var level = 0.5
    var maximum = 1.0
    var isVisible = false
    var isHovered = false
    var isEditing = false
    var isAccessibilityFocused = false
    var upperLimitAttempt = 0
    var traditionalSide = OSDLayout.traditionalSize.width
    var horizontalScale: CGFloat = 1

    var accessibilityValue: String {
        level.formatted(.percent.precision(.fractionLength(0)))
    }
}
