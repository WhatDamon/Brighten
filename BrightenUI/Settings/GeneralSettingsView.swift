import BrightenCore
import SwiftUI

struct GeneralSettingsView: View {
    @Environment(BrightnessInputController.self) private var input
    @Environment(LoginItemService.self) private var loginItem
    @Environment(OSDAppearancePreferences.self) private var osdPreferences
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

            Section { LoginItemSettingsView() }

            Section {
                OSDStylePicker(preferences: osdPreferences)
            } footer: {
                if !osdPreferences.supportsLiquidGlass {
                    Text(L10n.text("Liquid Glass styles require macOS 26 or later."))
                }
                if osdPreferences.appearance == .system || osdPreferences.appearance == .tahoe {
                    Text(L10n.text("Hover over the indicator to adjust brightness with the slider."))
                } else if osdPreferences.appearance == .traditional {
                    Text(L10n.text("Uses the classic macOS brightness indicator. Adjust brightness with the keyboard or menu bar."))
                } else if osdPreferences.appearance == .traditionalGlass {
                    Text(L10n.text("Classic layout with Liquid Glass. Adjust brightness with the keyboard or menu bar."))
                } else if osdPreferences.appearance == .legacy {
                    Text(L10n.text("A translucent dark indicator inspired by OS X 10.9 and earlier."))
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { loginItem.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            loginItem.refresh()
        }
    }
}
