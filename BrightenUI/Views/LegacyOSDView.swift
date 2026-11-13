import BrightenCore
import SwiftUI

/// Drawn from the pre-Yosemite reference: a transparent dark plate, rounded
/// eight-ray sun, and sixteen square segments. Opacity belongs to the window.
struct LegacyOSDView: View {
    let presentation: OSDPresentation

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 24, style: .circular)
                .fill(.black.opacity(0.28))
            sun
                .frame(width: 116, height: 116)
                .shadow(color: .black.opacity(0.3), radius: 0.5, y: 1)
                .offset(x: 42, y: 27)
            HStack(spacing: 2) {
                ForEach(0..<16, id: \.self) { index in
                    Rectangle()
                        .fill(.black.opacity(0.3))
                        .overlay(alignment: .leading) {
                            Rectangle().fill(.white)
                                .frame(width: 6.5 * max(0, min(1,
                                    presentation.level / presentation.maximum * 16 - Double(index))))
                        }
                        .frame(width: 6.5, height: 9)
                }
            }
            .shadow(color: .black.opacity(0.3), radius: 0.5, y: 1)
            .offset(x: 33, y: 164)
        }
        .frame(width: 200, height: 200)
        .scaleEffect(presentation.traditionalSide / OSDLayout.traditionalSize.width)
        .frame(width: presentation.traditionalSide, height: presentation.traditionalSide)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.text("Display brightness"))
        .accessibilityValue("\(Int((presentation.level / presentation.maximum * 100).rounded()))%")
    }

    private var sun: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let circle = Path(ellipseIn: CGRect(x: center.x - 21, y: center.y - 21, width: 42, height: 42))
            context.stroke(circle, with: .color(.white), lineWidth: 10)
            var rays = Path()
            for index in 0..<8 {
                let angle = Double(index) * .pi / 4
                rays.move(to: CGPoint(x: center.x + cos(angle) * 40, y: center.y + sin(angle) * 40))
                rays.addLine(to: CGPoint(x: center.x + cos(angle) * 53, y: center.y + sin(angle) * 53))
            }
            context.stroke(rays, with: .color(.white), style: StrokeStyle(lineWidth: 10, lineCap: .round))
        }
    }
}
