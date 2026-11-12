import AppKit
import SwiftUI

struct BrightnessSliderRow: View {
    @Environment(BrightnessController.self) private var brightness
    let displayID: CGDirectDisplayID
    let state: DisplayBrightnessState

    var body: some View {
        HStack {
            Button("调低亮度", systemImage: "sun.min.fill") {
                brightness.step(.down, fine: NSEvent.modifierFlags.contains([.option, .shift]), for: displayID,
                                feedback: .none)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .help("调低一格；按住 Option–Shift 精细调整")
            Slider(value: Binding(
                get: { brightness.devices[displayID]?.level ?? state.level },
                set: { brightness.setBrightness($0, for: displayID, feedback: .none) }
            ), in: 0...state.maximumLevel) {
                Text("\(state.hardware.name)亮度")
            }
            .labelsHidden()
            Button("调高亮度", systemImage: "sun.max.fill") {
                brightness.step(.up, fine: NSEvent.modifierFlags.contains([.option, .shift]), for: displayID,
                                feedback: .none)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .help("调高一格；按住 Option–Shift 精细调整")
            Text(state.canControl ? state.level.formatted(.percent.precision(.fractionLength(0))) : "—")
                .monospacedDigit()
                .frame(width: 42, alignment: .trailing)
                .accessibilityLabel("当前亮度")
        }
        .disabled(!state.canControl || brightness.isLoading || state.isChangingMode)
    }
}
