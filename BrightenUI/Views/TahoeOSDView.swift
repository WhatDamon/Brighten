import BrightenCore
import SwiftUI

/// macOS 26 layout validated in the standalone visual prototype.
@available(macOS 26.0, *)
struct TahoeOSDView: View {
    let presentation: OSDPresentation
    let onValueChange: @MainActor @Sendable (Double) -> Void
    let onHoverChange: @MainActor @Sendable (Bool) -> Void
    let onEditingChange: @MainActor @Sendable (Bool) -> Void
    let onAccessibilityFocusChange: @MainActor @Sendable (Bool) -> Void
    let onAccessibilityAdjustment: @MainActor @Sendable (AccessibilityAdjustmentDirection) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isInteractive: Bool { presentation.isHovered || presentation.isEditing }
    private var normalizedLevel: Double { min(1, max(0, presentation.level / presentation.maximum)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L10n.text("Display"))
                .font(.system(size: 13, weight: .semibold))
                .padding(.leading, 16)
                .padding(.top, 11)
            HStack(spacing: 7) {
                Image(systemName: "sun.min.fill")
                    .font(.system(size: 12, weight: .regular))
                    .frame(width: 12)
                    .accessibilityHidden(true)
                ZStack {
                    indicator
                        .opacity(isInteractive ? 0 : 1)
                        .accessibilityHidden(true)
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
                .frame(width: 226, height: 26)
                Image(systemName: "sun.max.fill")
                    .font(.system(size: 14, weight: .regular))
                    .frame(width: 14)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 15)
            .padding(.top, 4)
            Spacer(minLength: 0)
        }
        .frame(width: OSDLayout.tahoeSize.width, height: OSDLayout.tahoeSize.height)
        .foregroundStyle(.white.opacity(0.95))
        .glassEffect(SystemOSDGlass.material, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .scaleEffect(presentation.horizontalScale)
        .frame(width: OSDLayout.tahoeSize.width * presentation.horizontalScale,
               height: OSDLayout.tahoeSize.height * presentation.horizontalScale)
        .environment(\.controlActiveState, .key)
        .environment(\.appearsActive, true)
        .opacity(presentation.isVisible ? 1 : 0)
        .scaleEffect(presentation.isVisible || reduceMotion ? 1 : 0.9, anchor: .top)
        .contentShape(RoundedRectangle(cornerRadius: 24 * presentation.horizontalScale, style: .continuous))
        // Track the final transformed surface so enter/exit stays stable during presentation.
        .onContinuousHover { phase in
            switch phase {
            case .active: onHoverChange(true)
            case .ended: onHoverChange(false)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.14), value: isInteractive)
        .modifier(OSDAccessibility(presentation: presentation,
            onFocusChange: onAccessibilityFocusChange, onAdjustment: onAccessibilityAdjustment))
    }

    private var indicator: some View {
        VStack(spacing: 4) {
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.12))
                Capsule().fill(.white.opacity(0.98)).frame(width: 226 * normalizedLevel)
            }
            .frame(width: 226, height: 4)
            HStack(spacing: 0) {
                ForEach(0..<17, id: \.self) { index in
                    Circle().fill(.white.opacity(0.24)).frame(width: 1.5, height: 1.5)
                    if index < 16 { Spacer(minLength: 0) }
                }
            }
            .frame(width: 226)
        }
        .offset(y: 3)
    }
}
