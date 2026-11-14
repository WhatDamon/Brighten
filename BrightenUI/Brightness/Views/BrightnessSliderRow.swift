import AppKit
import BrightenCore
import SwiftUI

struct BrightnessSliderRow: View {
    @Environment(BrightnessController.self) private var brightness
    let displayID: CGDirectDisplayID
    let state: DisplayBrightnessState

    var body: some View {
        HStack(spacing: 8) {
            Button(L10n.text("Decrease brightness"), systemImage: "sun.min.fill") {
                brightness.step(.down, fine: NSEvent.modifierFlags.contains([.option, .shift]), for: displayID,
                                feedback: .none)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .font(.system(size: 12))
            .frame(width: 20, height: 24)
            .help(L10n.text("Decrease one step; hold Option–Shift for fine adjustments"))
            brightnessSlider
                .frame(maxWidth: .infinity)
                .frame(height: 24)
            Button(L10n.text("Increase brightness"), systemImage: "sun.max.fill") {
                brightness.step(.up, fine: NSEvent.modifierFlags.contains([.option, .shift]), for: displayID,
                                feedback: .none)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .font(.system(size: 14))
            .frame(width: 20, height: 24)
            .help(L10n.text("Increase one step; hold Option–Shift for fine adjustments"))
            Text(state.canControl ? state.level.formatted(.percent.precision(.fractionLength(0))) : "—")
                .font(.system(size: 12))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 38, alignment: .trailing)
                .accessibilityLabel(L10n.text("Current brightness"))
        }
        .disabled(!state.canControl || brightness.isLoading || state.isChangingMode)
    }

    @ViewBuilder
    private var brightnessSlider: some View {
        let value = Binding(
            get: { brightness.devices[displayID]?.level ?? state.level },
            set: { brightness.setBrightness($0, for: displayID, feedback: .none) }
        )
        let label = L10n.text("%@ brightness", state.hardware.name)
        if #available(macOS 26.0, *) {
            Slider(value: value, in: 0...state.maximumLevel) { Text(label) }
                .labelsHidden()
                .controlSize(.small)
        } else {
            LegacyBrightnessSlider(value: value, maximum: state.maximumLevel, label: label)
        }
    }

}
