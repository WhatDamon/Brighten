import AppKit
import SwiftUI

struct BrightnessMenu: View {
    @Environment(DisplayCatalog.self) private var displays
    @Environment(BrightnessController.self) private var brightness
    @Environment(MenuBarPopoverState.self) private var presentation
    let onOpenSettings: @MainActor () -> Void
    @State private var contentHeight: CGFloat = 240

    var body: some View {
        ScrollView {
            controls
                .frame(width: presentation.width)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(width: presentation.width, height: min(max(1, contentHeight), presentation.maximumHeight))
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 14) {
            if brightness.isLoading {
                ProgressView("正在读取亮度…").controlSize(.small)
            } else if displays.options.isEmpty {
                Text("未找到显示器。")
                    .foregroundStyle(.secondary)
                Button("重试") { Task { await brightness.refresh() } }
            }
            ForEach(displays.options) { display in
                if let state = brightness.devices[display.id] {
                    VStack(alignment: .leading, spacing: 6) {
                        if displays.options.count > 1 {
                            Text(display.name)
                                .font(.headline)
                                .lineLimit(1)
                                .help(display.name)
                        }
                        if state.canControl {
                            BrightnessSliderRow(displayID: display.id, state: state)
                        }
                        if state.isChangingMode {
                            ProgressView("正在更新显示设置…").controlSize(.small)
                        } else if state.needsHDRRecovery {
                            Text("亮度调节已暂停。")
                                .font(.caption).foregroundStyle(.secondary)
                            Button("恢复显示设置") { brightness.setHDRBoost(false, for: display.id) }
                                .disabled(brightness.isLoading)
                        } else if state.error != nil {
                            HStack {
                                Text("暂时无法调整亮度。")
                                    .font(.caption).foregroundStyle(.secondary)
                                Spacer()
                                Button("重试") { Task { await brightness.refresh() } }
                                    .disabled(brightness.isLoading)
                            }
                        } else if !state.canControl {
                            Text("此屏幕暂不支持亮度调节。")
                                .font(.caption).foregroundStyle(.secondary)
                            if state.hardware.uuid != nil {
                                Button("启用软件亮度…", action: onOpenSettings)
                            }
                        } else if !state.hardware.canControl || state.externalHDRActive {
                            Text("软件亮度")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }

            Divider()
            BrightnessKeyboardPermission()
            AutomaticBrightnessToggle()
            HStack {
                Button("设置…", action: onOpenSettings)
                    .keyboardShortcut(",")
                Spacer()
                Button("退出") { NSApp.terminate(nil) }
                    .keyboardShortcut("q")
            }
        }
        .buttonStyle(.borderless)
        .padding(16)
    }
}
