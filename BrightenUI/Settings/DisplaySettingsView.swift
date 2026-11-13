import BrightenCore
import SwiftUI

struct DisplaySettingsView: View {
    @Environment(BrightnessController.self) private var brightness
    @Environment(DisplayCatalog.self) private var displays
    @State private var selectedID: UInt32?

    private var selectedDisplay: DisplayOption? {
        displays.options.first(where: { $0.id == selectedID }) ?? displays.options.first
    }

    var body: some View {
        Form {
            if brightness.isLoading {
                ProgressView(L10n.text("Reading displays…"))
            } else if let display = selectedDisplay {
                Section {
                    if displays.options.count > 1 {
                        Picker(L10n.text("Displays"), selection: Binding(
                            get: { selectedDisplay?.id ?? display.id },
                            set: { selectedID = $0 }
                        )) {
                            ForEach(displays.options) { option in Text(option.name).tag(option.id) }
                        }
                    } else {
                        Label(display.name, systemImage: "display")
                            .font(.headline)
                    }
                }

                if let state = brightness.devices[display.id] {
                    Section {
                        BrightnessOptionsView(displayID: display.id, state: state)
                            .id(display.id)
                        if !hasOptions(state), state.error == nil, !state.isChangingMode, !state.needsHDRRecovery {
                            Text(state.canControl ? L10n.text("This display uses system brightness and needs no additional settings.") : L10n.text("Brightness control is not available for this display."))
                                .foregroundStyle(.secondary)
                        }
                    } footer: {
                        Text(L10n.text("These settings apply only to the selected display. Adjust brightness with the keyboard or menu bar."))
                    }
                } else {
                    Text(L10n.text("Updating the display connection…")).foregroundStyle(.secondary)
                }
            } else {
                ContentUnavailableView(L10n.text("No displays found"), systemImage: "display",
                                       description: Text(L10n.text("Connect a display to adjust its settings here.")))
            }
        }
        .formStyle(.grouped)
        .onChange(of: displays.options.map(\.id)) {
            if !displays.options.contains(where: { $0.id == selectedID }) {
                selectedID = displays.options.first?.id
            }
        }
    }

    private func hasOptions(_ state: DisplayBrightnessState) -> Bool {
        (!state.hardware.isBuiltin && state.hardware.uuid != nil)
            || state.hdrCapability.canBoost || state.hdrBoostEnabled
    }
}
