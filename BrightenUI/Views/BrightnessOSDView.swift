import BrightenCore
import SwiftUI

private enum OSDStyle {
    static let symbolSize: CGFloat = 28
    static let trackWidth: CGFloat = 214
    static let trackHeight: CGFloat = 4
    static let segmentCount = 16
    static let segmentGap: CGFloat = 0.6
}

@available(macOS 26.0, *)
struct BrightnessOSDView: View {
    let presentation: OSDPresentation
    let onValueChange: @MainActor @Sendable (Double) -> Void
    let onHoverChange: @MainActor @Sendable (Bool) -> Void
    let onEditingChange: @MainActor @Sendable (Bool) -> Void
    let onAccessibilityFocusChange: @MainActor @Sendable (Bool) -> Void
    let onAccessibilityAdjustment: @MainActor @Sendable (AccessibilityAdjustmentDirection) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isInteractive: Bool { presentation.isHovered || presentation.isEditing }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: BrightnessLevel(presentation.level / presentation.maximum)?.symbolName ?? "sun.min.fill")
                .font(.system(size: OSDStyle.symbolSize, weight: .regular))
                .frame(width: OSDStyle.symbolSize)
                .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                .symbolEffect(
                    .bounce,
                    options: .nonRepeating,
                    value: reduceMotion ? 0 : presentation.upperLimitAttempt
                )
                .accessibilityHidden(true)
            ZStack {
                BrightnessTrack(level: presentation.level / presentation.maximum)
                    .opacity(isInteractive ? 0 : 1)
                    .accessibilityHidden(isInteractive)
                Slider(
                    value: Binding(get: { presentation.level }, set: onValueChange),
                    in: 0...presentation.maximum,
                    onEditingChanged: onEditingChange
                ) {
                    Text(L10n.text("Display brightness"))
                }
                .labelsHidden()
                .controlSize(.small)
                .tint(.white)
                .opacity(isInteractive ? 1 : 0)
                .allowsHitTesting(isInteractive)
                .accessibilityHidden(!isInteractive)
            }
            .frame(width: OSDStyle.trackWidth, height: 28)
        }
        .animation(reduceMotion || presentation.isEditing ? nil : .linear(duration: 0.07), value: presentation.level)
        .padding(.leading, 22)
        .padding(.trailing, 32)
        .frame(width: OSDLayout.size.width, height: OSDLayout.size.height)
        .foregroundStyle(.white)
        .glassEffect(SystemOSDGlass.material, in: Capsule())
        .scaleEffect(presentation.horizontalScale)
        .frame(width: OSDLayout.size.width * presentation.horizontalScale,
               height: OSDLayout.size.height * presentation.horizontalScale)
        .environment(\.controlActiveState, .key)
        .environment(\.appearsActive, true)
        .contentShape(Capsule())
        .onContinuousHover { phase in
            switch phase {
            case .active: onHoverChange(true)
            case .ended: onHoverChange(false)
            }
        }
        .opacity(presentation.isVisible ? 1 : 0)
        .scaleEffect(presentation.isVisible || reduceMotion ? 1 : 0.9, anchor: .top)
        .animation(reduceMotion ? nil : OSDMotion.hover, value: isInteractive)
        .modifier(OSDAccessibility(presentation: presentation,
            onFocusChange: onAccessibilityFocusChange, onAdjustment: onAccessibilityAdjustment))
    }
}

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

private struct BrightnessTrack: View {
    let level: Double

    private var segmentWidth: CGFloat {
        (OSDStyle.trackWidth - CGFloat(OSDStyle.segmentCount - 1) * OSDStyle.segmentGap)
            / CGFloat(OSDStyle.segmentCount)
    }

    var body: some View {
        HStack(spacing: OSDStyle.segmentGap) {
            ForEach(0..<OSDStyle.segmentCount, id: \.self) { index in
                Rectangle()
                    .fill(.white.opacity(0.22))
                    .overlay(alignment: .leading) {
                        Rectangle()
                            .fill(.white)
                            .frame(width: segmentWidth * max(0, min(1, level * 16 - Double(index))))
                    }
                    .frame(width: segmentWidth, height: OSDStyle.trackHeight)
            }
        }
        .clipShape(Capsule())
        .frame(width: OSDStyle.trackWidth, height: OSDStyle.trackHeight)
    }
}
