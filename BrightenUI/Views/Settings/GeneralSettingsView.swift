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
                        Text("F1/F2 调节鼠标所在屏幕")
                        Text("按住 Option–Shift 可精细调节。")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .accessibilityLabel("F1/F2 调节鼠标所在屏幕")
                BrightnessKeyboardPermission()
                Toggle("显示菜单栏图标", isOn: $showMenuBarIcon)
                if !showMenuBarIcon {
                    Text("重新打开 Brighten 即可进入设置。")
                        .font(.caption).foregroundStyle(.secondary)
                }
                AutomaticBrightnessToggle()
            }

            Section {
                Picker("OSD 样式", selection: .constant("system")) {
                    Text("系统风格").tag("system")
                }
                .disabled(true)
                Toggle("登录时启动 Brighten", isOn: .constant(false))
                    .disabled(true)
            } footer: {
                Text("样式切换与开机自启尚未提供，以上两项暂为占位。")
            }
        }
        .formStyle(.grouped)
    }
}
