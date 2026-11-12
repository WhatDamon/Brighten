import SwiftUI

struct BrightnessInputControls: View {
    @Environment(BrightnessInputController.self) private var input

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle("F1/F2 调节鼠标所在屏幕", isOn: Binding(
                get: { input.keys.isEnabled }, set: { input.keys.isEnabled = $0 }
            ))
            if input.keys.isEnabled && !input.keys.isActive {
                Button(input.keys.needsPermission ? "授权键盘亮度控制…" : "重试键盘亮度控制") {
                    input.keys.requestPermission()
                }
                .help("需要在系统设置中允许 Brighten 使用辅助功能；未授权时不拦截按键。")
            }
            if input.automatic.hasBuiltin {
                Toggle("自动亮度", isOn: Binding(
                    get: { input.automatic.isEnabled }, set: { input.automatic.isEnabled = $0 }
                ))
                if input.automatic.isEnabled && input.automatic.isPaused {
                    Text("内建屏幕亮度源暂不可用，外屏保持当前亮度。")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
}
