import BrightenCore
import SwiftUI

/// Classic proportions with the Control Center glass recipe documented in
/// docs/native-osd-glass.md. The native OSD helper itself is not restyled.
struct TraditionalGlassOSDView: View {
    let presentation: OSDPresentation
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            Image(systemName: "sun.max")
                .font(.system(size: 100, weight: .regular))
                .frame(height: 112)
                .symbolEffect(.bounce, options: .nonRepeating,
                              value: reduceMotion ? 0 : presentation.upperLimitAttempt)
                .accessibilityHidden(true)
            Spacer(minLength: 0)
            HStack(spacing: 1) {
                ForEach(0..<16, id: \.self) { index in
                    let width = (OSDLayout.traditionalSize.width - 40 - 15) / 16
                    Rectangle()
                        .fill(.white.opacity(0.2))
                        .overlay(alignment: .leading) {
                            Rectangle().fill(.white)
                                .frame(width: width * max(0, min(1,
                                    presentation.level / presentation.maximum * 16 - Double(index))))
                        }
                        .frame(width: width)
                }
            }
            .frame(height: 7)
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
            .accessibilityHidden(true)
        }
        .frame(width: OSDLayout.traditionalSize.width, height: OSDLayout.traditionalSize.height)
        .foregroundStyle(.white)
        .glassEffect(SystemOSDGlass.material, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .scaleEffect(presentation.traditionalSide / OSDLayout.traditionalSize.width)
        .frame(width: presentation.traditionalSide, height: presentation.traditionalSide)
        .environment(\.controlActiveState, .key)
        .environment(\.appearsActive, true)
        .opacity(presentation.isVisible ? 1 : 0)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.text("Display brightness"))
        .accessibilityValue("\(Int((presentation.level * 100).rounded()))%")
    }
}
