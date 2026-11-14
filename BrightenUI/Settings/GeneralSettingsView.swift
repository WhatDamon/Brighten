import BrightenCore
import SwiftUI

struct GeneralSettingsView: View {
    @Environment(BrightnessInputController.self) private var input
    @Environment(LoginItemService.self) private var loginItem
    @Environment(OSDAppearancePreferences.self) private var osdPreferences
    @AppStorage("showMenuBarIcon") private var showMenuBarIcon = true

    var body: some View {
        groupedPreferences
            .onAppear { loginItem.refresh() }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                loginItem.refresh()
            }
    }

    private var groupedPreferences: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    keyboardToggle
                    Text(L10n.text("Hold Option–Shift for fine adjustments."))
                        .modifier(SettingsNote())
                    BrightnessKeyboardPermission()
                        .controlSize(.small)
                }
                menuBarOption
                AutomaticBrightnessToggle()
            }
            Section { LoginItemSettingsView() }
            Section {
                OSDStylePicker(preferences: osdPreferences)
            } footer: {
                osdNotes
            }
        }
        .formStyle(.grouped)
        .toggleStyle(.switch)
    }

    private var keyboardToggle: some View {
        Toggle(L10n.text("Use F1/F2 for the display under the pointer"), isOn: Binding(
            get: { input.keys.isEnabled }, set: { input.keys.isEnabled = $0 }
        ))
        .fixedSize(horizontal: false, vertical: true)
    }

    private var menuBarOption: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(L10n.text("Show menu bar icon"), isOn: $showMenuBarIcon)
            if !showMenuBarIcon {
                Text(L10n.text("Reopen Brighten to access settings."))
                    .modifier(SettingsNote())
            }
        }
    }

    private var osdNotes: some View {
        // A Section footer with multiple children is laid out horizontally on
        // older macOS. Give both paragraphs one explicit vertical container.
        VStack(alignment: .leading, spacing: 6) {
            Text(osdDescription)
            if !osdPreferences.supportsLiquidGlass {
                Text(L10n.text("Liquid Glass styles require macOS 26 or later."))
            }
        }
        .modifier(SettingsNote())
    }

    private var osdDescription: String {
        switch osdPreferences.appearance {
        case .system, .tahoe:
            L10n.text("Hover over the indicator to adjust brightness with the slider.")
        case .traditional:
            L10n.text("Uses the classic macOS brightness indicator. Adjust brightness with the keyboard or menu bar.")
        case .traditionalGlass:
            L10n.text("Classic layout with Liquid Glass. Adjust brightness with the keyboard or menu bar.")
        case .legacy:
            L10n.text("A translucent dark indicator inspired by OS X 10.9 and earlier.")
        }
    }
}
