import BrightenCore
import SwiftUI

struct BrightnessOptionsView: View {
    @Environment(BrightnessController.self) private var brightness
    let displayID: UInt32
    let state: DisplayBrightnessState

    var body: some View {
        if !state.hardware.isBuiltin, state.hardware.uuid != nil {
            Toggle(isOn: Binding(
                get: { state.preferences.softwareDimming != .disabled },
                set: { enabled in
                    var preferences = state.preferences
                    preferences.softwareDimming = enabled ? .gamma : .disabled
                    brightness.setPreferences(preferences, for: displayID)
                }
            )) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(state.hardware.canControl ? L10n.text("Extra dimming") : L10n.text("Software brightness"))
                    Text(state.hardware.canControl
                         ? L10n.text("Dim further at low brightness. Applies on the next adjustment.")
                         : L10n.text("Dim the image using software without changing the display backlight."))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .accessibilityLabel(state.hardware.canControl ? L10n.text("Extra dimming") : L10n.text("Software brightness"))
            .disabled(brightness.isLoading || state.isChangingMode || state.hdrBoostEnabled
                      || state.externalHDRActive || state.needsHDRRecovery)
        }

        if state.hdrCapability.canBoost || state.hdrBoostEnabled {
            Toggle(isOn: Binding(
                get: { state.hdrBoostEnabled },
                set: { brightness.setHDRBoost($0, for: displayID) }
            )) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L10n.text("Extra brightness"))
                    Text(L10n.text("Allow brightness above 100%. Off at every launch."))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .accessibilityLabel(L10n.text("Extra brightness"))
            .disabled(brightness.isLoading || state.isChangingMode || state.needsHDRRecovery
                      || (!state.hdrBoostEnabled && (state.hdrFailureReason != nil || !state.hdrCapability.canBoost)))
        }

        if state.isChangingMode {
            ProgressView(L10n.text("Updating display settings…")).controlSize(.small)
        } else if state.needsHDRRecovery {
            Text(L10n.text("Display settings need to be restored. Brightness control is paused."))
                .font(.caption).foregroundStyle(.secondary)
            Button(L10n.text("Restore display settings")) { brightness.setHDRBoost(false, for: displayID) }
                .disabled(brightness.isLoading)
        } else if state.error != nil {
            HStack {
                Text(L10n.text("Brightness cannot be adjusted right now."))
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button(L10n.text("Retry")) { Task { await brightness.refresh() } }
                    .disabled(brightness.isLoading)
            }
        }
    }
}
