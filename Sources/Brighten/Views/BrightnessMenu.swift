import AppKit
import SwiftUI

struct BrightnessMenu: View {
    @Environment(OSDController.self) private var osd
    @Environment(DisplayCatalog.self) private var displays
    @Environment(BrightnessController.self) private var brightness
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if brightness.isLoading {
                ProgressView("正在读取亮度…")
            }
            ForEach(displays.options) { display in
                if let state = brightness.devices[display.id] {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(display.name)
                            .font(.headline)
                            .lineLimit(1)
                        if state.canControl {
                            BrightnessSliderRow(displayID: display.id, state: state)
                        }
                        Text(status(for: state))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Divider()
            BrightnessInputControls()
            HStack {
                Button("重新读取") { Task { await brightness.refresh() } }
                    .disabled(brightness.isLoading)
                Spacer()
                Button("打开亮度窗口") {
                    openWindow(id: "preview")
                    NSApp.activate(ignoringOtherApps: true)
                }
            }
            Button("退出 Brighten") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        }
        .buttonStyle(.borderless)
        .padding(16)
        .frame(width: 320)
        .task { await brightness.synchronizeReadings() }
    }

    private func status(for state: DisplayBrightnessState) -> String {
        if state.isChangingMode { return "正在切换显示模式…" }
        if !state.canControl { return "可在亮度窗口中启用软件调光" }
        if state.error != nil { return "亮度读取或写入失败，请重新读取" }
        return state.isWriting ? "正在调整亮度…" : state.backendDescription
    }
}
