import BrightenCore
import SwiftUI

struct BrightnessOptionsView: View {
    @Environment(BrightnessController.self) private var brightness
    let displayID: UInt32
    let state: DisplayBrightnessState

    var body: some View {
        if !state.hardware.isBuiltin, state.hardware.uuid != nil {
            Toggle(isOn: Binding(
                get: { state.preferences.softwareDimming != .disabled },
                set: { enabled in
                    var preferences = state.preferences
                    preferences.softwareDimming = enabled ? .gamma : .disabled
                    brightness.setPreferences(preferences, for: displayID)
                }
            )) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(state.hardware.canControl ? "额外压暗" : "软件亮度")
                    Text(state.hardware.canControl
                         ? "在低亮度下进一步压暗，下次调节时生效。"
                         : "通过软件压暗画面，不改变显示器背光。")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .accessibilityLabel(state.hardware.canControl ? "额外压暗" : "软件亮度")
            .disabled(brightness.isLoading || state.isChangingMode || state.hdrBoostEnabled
                      || state.externalHDRActive || state.needsHDRRecovery)
        }

        if state.hdrCapability.canBoost || state.hdrBoostEnabled {
            Toggle(isOn: Binding(
                get: { state.hdrBoostEnabled },
                set: { brightness.setHDRBoost($0, for: displayID) }
            )) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("额外亮度")
                    Text("允许亮度超过 100%；每次启动默认关闭。")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .accessibilityLabel("额外亮度")
            .disabled(brightness.isLoading || state.isChangingMode || state.needsHDRRecovery
                      || (!state.hdrBoostEnabled && (state.hdrFailureReason != nil || !state.hdrCapability.canBoost)))
        }

        if state.isChangingMode {
            ProgressView("正在更新显示设置…").controlSize(.small)
        } else if state.needsHDRRecovery {
            Text("显示设置需要恢复，亮度调节已暂停。")
                .font(.caption).foregroundStyle(.secondary)
            Button("恢复显示设置") { brightness.setHDRBoost(false, for: displayID) }
                .disabled(brightness.isLoading)
        } else if state.error != nil {
            HStack {
                Text("暂时无法调整亮度。")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("重试") { Task { await brightness.refresh() } }
                    .disabled(brightness.isLoading)
            }
        }
    }
}
