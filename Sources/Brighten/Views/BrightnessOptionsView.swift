import BrightenCore
import SwiftUI

struct BrightnessOptionsView: View {
    let displayID: UInt32
    let state: DisplayBrightnessState
    @Environment(BrightnessController.self) private var brightness

    var body: some View {
        DisclosureGroup("调光选项") {
            VStack(alignment: .leading, spacing: 12) {
                Toggle("平滑调节", isOn: preference(\.smoothTransitions))
                Picker("亮度曲线", selection: preference(\.curve)) {
                    Text("柔和 · 0.5").tag(0.5)
                    Text("偏柔和 · 0.75").tag(0.75)
                    Text("线性 · 1.0").tag(1.0)
                    Text("偏低亮度 · 1.5").tag(1.5)
                    Text("低亮度优先 · 2.0").tag(2.0)
                }
                Picker("软件调光", selection: preference(\.softwareDimming)) {
                    Text("关闭").tag(SoftwareDimming.disabled)
                    Text("Gamma").tag(SoftwareDimming.gamma)
                    Text("遮罩").tag(SoftwareDimming.shade)
                }
                .disabled(state.hardware.uuid == nil)
                Text(state.hardware.canControl
                     ? "开启后，低于 15% 时叠加软件压暗；下一次调节生效。"
                     : "此显示器可选择软件调光；它不会直接调整背光。")
                    .font(.caption).foregroundStyle(.secondary)
                if !state.hardware.isBuiltin {
                    Toggle("跟随内建屏幕的自动亮度", isOn: preference(\.followsBuiltin))
                        .disabled(!state.canControl || !brightness.devices.values.contains(where: { $0.hardware.isBuiltin }))
                    Text("保留当前亮度差；手动调整会更新差值。")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .disabled(state.isChangingMode || state.hdrBoostEnabled || state.needsHDRRecovery)

            Toggle("HDR / EDR 增亮", isOn: Binding(
                get: { state.hdrBoostEnabled },
                set: { brightness.setHDRBoost($0, for: displayID) }
            ))
            .disabled(state.isChangingMode || ((state.hdrFailureReason != nil || !state.hdrCapability.canBoost) && !state.hdrBoostEnabled))
            .padding(.top, 8)
            if state.needsHDRRecovery {
                Button("恢复显示模式") { brightness.setHDRBoost(false, for: displayID) }
                    .disabled(state.isChangingMode)
            }
            Text(state.hdrBoostEnabled
                 ? "亮度滑块已扩展到 200%；关闭后恢复由本应用切换的 HDR 模式。"
                 : state.hdrFailureReason ?? state.hdrCapability.reason ?? "默认关闭；开启后可使用同一滑块超过 100%。")
                .font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .disabled(brightness.isLoading)
    }

    private func preference<Value>(_ path: WritableKeyPath<BrightnessPreferences, Value>) -> Binding<Value> {
        Binding(get: { state.preferences[keyPath: path] }, set: { value in
            var preferences = state.preferences
            preferences[keyPath: path] = value
            brightness.setPreferences(preferences, for: displayID)
        })
    }
}
