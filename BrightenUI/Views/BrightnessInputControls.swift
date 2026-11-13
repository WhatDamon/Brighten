import SwiftUI

struct BrightnessInputControls: View {
    @Environment(BrightnessInputController.self) private var input

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle("F1/F2 调节鼠标所在屏幕", isOn: Binding(
                get: { input.keys.isEnabled }, set: { input.keys.isEnabled = $0 }
            ))
            BrightnessKeyboardPermission()
            AutomaticBrightnessToggle()
        }
    }
}

struct BrightnessKeyboardPermission: View {
    @Environment(BrightnessInputController.self) private var input

    var body: some View {
        if input.keys.isEnabled && !input.keys.isActive {
            Button(input.keys.needsPermission ? "授权键盘亮度控制…" : "重试键盘亮度控制") {
                input.keys.requestPermission()
            }
            .help("在系统设置中允许 Brighten 使用辅助功能后，F1/F2 才能调整鼠标所在屏幕。")
        }
    }
}

struct AutomaticBrightnessToggle: View {
    @Environment(BrightnessInputController.self) private var input

    var body: some View {
        if input.automatic.hasBuiltin {
            Toggle("自动亮度", isOn: Binding(
                get: { input.automatic.isEnabled }, set: { input.automatic.isEnabled = $0 }
            ))
            .help("随内建屏幕的亮度变化调整外接显示器，并保留各屏亮度差。")
            if input.automatic.isEnabled && input.automatic.isPaused {
                Text("自动亮度已暂停，外屏保持当前亮度。")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
