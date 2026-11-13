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
                ProgressView("正在读取显示器…")
            } else if let display = selectedDisplay {
                Section {
                    if displays.options.count > 1 {
                        Picker("显示器", selection: Binding(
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
                            Text(state.canControl ? "此显示器使用系统亮度，无需额外设置。" : "此显示器暂不支持亮度调节。")
                                .foregroundStyle(.secondary)
                        }
                    } footer: {
                        Text("这些设置仅用于当前选择的显示器。亮度可通过键盘或菜单栏调整。")
                    }
                } else {
                    Text("显示器连接正在更新…").foregroundStyle(.secondary)
                }
            } else {
                ContentUnavailableView("未找到显示器", systemImage: "display",
                                       description: Text("连接显示器后，可在这里调整它的设置。"))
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
