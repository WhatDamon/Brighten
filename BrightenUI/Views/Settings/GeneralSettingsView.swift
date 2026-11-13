import BrightenCore
import SwiftUI

struct GeneralSettingsView: View {
    @Environment(BrightnessInputController.self) private var input
    @AppStorage("showMenuBarIcon") private var showMenuBarIcon = true

    var body: some View {
        Form {
            Section {
                Toggle(isOn: Binding(
                    get: { input.keys.isEnabled }, set: { input.keys.isEnabled = $0 }
                )) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(L10n.text("Use F1/F2 for the display under the pointer"))
                        Text(L10n.text("Hold Option–Shift for fine adjustments."))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .accessibilityLabel(L10n.text("Use F1/F2 for the display under the pointer"))
                BrightnessKeyboardPermission()
                Toggle(L10n.text("Show menu bar icon"), isOn: $showMenuBarIcon)
                if !showMenuBarIcon {
                    Text(L10n.text("Reopen Brighten to access settings."))
                        .font(.caption).foregroundStyle(.secondary)
                }
                AutomaticBrightnessToggle()
            }

            Section {
                Picker(L10n.text("OSD style"), selection: .constant("system")) {
                    Text(L10n.text("System style")).tag("system")
                }
                .disabled(true)
                Toggle(L10n.text("Launch Brighten at login"), isOn: .constant(false))
                    .disabled(true)
            } footer: {
                Text(L10n.text("OSD styles and launch at login are not available yet. These controls are placeholders."))
            }
        }
        .formStyle(.grouped)
    }
}
