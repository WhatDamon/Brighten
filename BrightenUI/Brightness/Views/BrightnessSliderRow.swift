import AppKit
import BrightenCore
import SwiftUI

struct BrightnessSliderRow: View {
    @Environment(BrightnessController.self) private var brightness
    let displayID: CGDirectDisplayID
    let state: DisplayBrightnessState

    var body: some View {
        HStack {
            Button(L10n.text("Decrease brightness"), systemImage: "sun.min.fill") {
                brightness.step(.down, fine: NSEvent.modifierFlags.contains([.option, .shift]), for: displayID,
                                feedback: .none)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .help(L10n.text("Decrease one step; hold Option–Shift for fine adjustments"))
            Slider(value: Binding(
                get: { brightness.devices[displayID]?.level ?? state.level },
                set: { brightness.setBrightness($0, for: displayID, feedback: .none) }
            ), in: 0...state.maximumLevel) {
                Text(L10n.text("%@ brightness", state.hardware.name))
            }
            .labelsHidden()
            Button(L10n.text("Increase brightness"), systemImage: "sun.max.fill") {
                brightness.step(.up, fine: NSEvent.modifierFlags.contains([.option, .shift]), for: displayID,
                                feedback: .none)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .help(L10n.text("Increase one step; hold Option–Shift for fine adjustments"))
            Text(state.canControl ? state.level.formatted(.percent.precision(.fractionLength(0))) : "—")
                .monospacedDigit()
                .frame(width: 42, alignment: .trailing)
                .accessibilityLabel(L10n.text("Current brightness"))
        }
        .disabled(!state.canControl || brightness.isLoading || state.isChangingMode)
    }
}
