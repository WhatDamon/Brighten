import AppKit
import SwiftUI

struct BrightnessView: View {
    @Environment(OSDController.self) private var osd
    @Environment(DisplayCatalog.self) private var displays
    @Environment(BrightnessController.self) private var brightness
    @State private var selection: CGDirectDisplayID = 0
    @State private var editingDisplayID: CGDirectDisplayID?

    private var targetID: CGDirectDisplayID? {
        editingDisplayID ?? displays.screen(for: selection)?.displayID
    }

    var body: some View {
        Form {
            Section("显示器亮度") {
                Picker("显示器", selection: $selection) {
                    Text("鼠标所在显示器").tag(CGDirectDisplayID(0))
                    ForEach(displays.options) { display in Text(display.name).tag(display.id) }
                }
                if brightness.isLoading {
                    ProgressView("正在读取亮度…")
                } else if let id = targetID, let state = brightness.devices[id] {
                    BrightnessSliderRow(displayID: id, state: state) { editing in
                        editingDisplayID = editing ? id : nil
                    }
                    Text(state.error ?? (state.isChangingMode ? "正在切换显示模式…" :
                        state.isWriting ? "正在调整亮度…" : state.backendDescription))
                        .font(.caption)
                        .foregroundStyle(state.error == nil ? .secondary : Color.orange)
                        .fixedSize(horizontal: false, vertical: true)
                    BrightnessOptionsView(displayID: id, state: state)
                } else {
                    Text("未找到所选显示器。")
                        .foregroundStyle(.secondary)
                }
                Toggle("保持亮度提示显示", isOn: Binding(
                    get: { osd.isPinned },
                    set: {
                        osd.setPinned($0)
                        if let id = targetID { brightness.showOSD(for: id) }
                    }
                ))
            }
            Section { BrightnessInputControls() }
            HStack {
                Button("重新读取") { Task { await brightness.refresh() } }
                    .disabled(brightness.isLoading)
                Spacer()
                Button("显示提示") { if let id = targetID { brightness.showOSD(for: id) } }
                    .disabled(brightness.isLoading || targetID.flatMap { brightness.devices[$0]?.canControl } != true)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
        .task { await brightness.synchronizeReadings() }
        .onChange(of: selection) { editingDisplayID = nil }
        .onChange(of: displays.options.map(\.id)) {
            editingDisplayID = nil
            if selection != 0, !displays.options.contains(where: { $0.id == selection }) { selection = 0 }
        }
        .onDisappear { osd.hide() }
    }
}

struct BrightnessSliderRow: View {
    let displayID: CGDirectDisplayID
    let state: DisplayBrightnessState
    var onEditing: (Bool) -> Void = { _ in }
    @Environment(BrightnessController.self) private var brightness

    var body: some View {
        HStack {
            Button("调低亮度", systemImage: "sun.min.fill") {
                brightness.step(.down, fine: NSEvent.modifierFlags.contains([.option, .shift]), for: displayID)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .help("调低一格；按住 Option–Shift 精细调整")
            Slider(
                value: Binding(
                    get: { brightness.devices[displayID]?.level ?? state.level },
                    set: { brightness.setBrightness($0, for: displayID) }
                ), in: 0...state.maximumLevel, onEditingChanged: onEditing
            ) { Text("\(state.hardware.name)亮度") }
            .labelsHidden()
            Button("调高亮度", systemImage: "sun.max.fill") {
                brightness.step(.up, fine: NSEvent.modifierFlags.contains([.option, .shift]), for: displayID)
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .help("调高一格；按住 Option–Shift 精细调整")
            Text(state.canControl ? state.level.formatted(.percent.precision(.fractionLength(0))) : "—")
                .monospacedDigit()
                .frame(width: 42, alignment: .trailing)
        }
        .disabled(!state.canControl || brightness.isLoading || state.isChangingMode)
    }
}
