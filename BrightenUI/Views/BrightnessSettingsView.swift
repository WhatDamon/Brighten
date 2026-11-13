import AppKit
import SwiftUI

struct BrightnessSettingsView: View {
    @Environment(BrightnessController.self) private var brightness
    @Environment(DisplayCatalog.self) private var displays
    @Environment(BrightnessInputController.self) private var input
    @AppStorage("showMenuBarIcon") private var showMenuBarIcon = true

    var body: some View {
        Form {
            Section {
                BrightnessInputControls()
                Toggle(isOn: $showMenuBarIcon) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("显示菜单栏图标")
                        if !showMenuBarIcon {
                            Text("重新打开 Brighten 即可进入设置。")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                .accessibilityLabel("显示菜单栏图标")
                .accessibilityHint("隐藏后，重新打开 Brighten 即可进入设置。")
            }

            ForEach(displays.options) { display in
                if let state = brightness.devices[display.id],
                   (!state.hardware.isBuiltin && state.hardware.uuid != nil)
                    || state.hdrCapability.canBoost || state.hdrBoostEnabled || state.needsHDRRecovery {
                    Section(display.name) {
                        BrightnessOptionsView(displayID: display.id, state: state)
                    }
                }
            }

            Section {
                HStack {
                    Button("复制诊断信息", action: copyDiagnostics)
                    Spacer()
                    Button("退出 Brighten") { NSApp.terminate(nil) }
                }
                .buttonStyle(.borderless)
            }
        }
        .formStyle(.grouped)
        .frame(width: 440, height: 440)
    }

    private func copyDiagnostics() {
        var lines = ["Brighten", ProcessInfo.processInfo.operatingSystemVersionString]
        lines.append("Keyboard: enabled=\(input.keys.isEnabled), active=\(input.keys.isActive), needsPermission=\(input.keys.needsPermission)")
        lines.append("Automatic: enabled=\(input.automatic.isEnabled), hasBuiltin=\(input.automatic.hasBuiltin), paused=\(input.automatic.isPaused)")
        for display in displays.options {
            guard let state = brightness.devices[display.id] else { continue }
            lines.append("\(display.name): \(state.backendDescription), \(state.level), curve=\(state.preferences.curveExponent), dimming=\(state.preferences.softwareDimming.rawValue)")
            if let error = state.error { lines.append(error) }
            if let reason = state.hdrFailureReason { lines.append(reason) }
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(lines.joined(separator: "\n"), forType: .string)
    }
}
