import AppKit
import SwiftUI

struct PreviewView: View {
    @Environment(OSDController.self) private var osd
    @Environment(DisplayCatalog.self) private var displays
    @State private var displayID: CGDirectDisplayID = 0

    var body: some View {
        Form {
            Section {
                Picker("显示位置", selection: $displayID) {
                    Text("鼠标所在显示器").tag(CGDirectDisplayID(0))
                    ForEach(displays.options) { display in
                        Text(display.name).tag(display.id)
                    }
                }
                HStack {
                    Button("调低亮度", systemImage: "sun.min.fill") { step(-1) }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                    Slider(
                        value: Binding(get: { osd.presentation.level }, set: { show(value: $0) }),
                        in: 0...1
                    ) {
                        Text("预览亮度")
                    }
                    Button("调高亮度", systemImage: "sun.max.fill") { step(1) }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                    Text(osd.presentation.level, format: .percent.precision(.fractionLength(0)))
                        .monospacedDigit()
                        .frame(width: 40, alignment: .trailing)
                }
                Toggle("保持提示显示", isOn: Binding(
                    get: { osd.isPinned },
                    set: { osd.setPinned($0); show() }
                ))
            } header: {
                Text("亮度提示预览")
            } footer: {
                Text("此阶段仅展示屏幕提示，不会改变显示器亮度。")
            }

            HStack {
                Button("隐藏提示") { osd.hide() }
                Spacer()
                Button("显示提示") { show() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.return, modifiers: [])
            }
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
        .onChange(of: displayID) { show() }
        .onDisappear { osd.hide() }
    }

    private func show(value: Double? = nil) {
        guard let screen = displays.screen(for: displayID) else { return }
        osd.show(value: value ?? osd.presentation.level, on: screen)
    }

    private func step(_ direction: Double) {
        show(value: osd.presentation.level + direction / 16)
    }
}

struct PreviewMenu: View {
    @Environment(OSDController.self) private var osd
    @Environment(DisplayCatalog.self) private var displays
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("预览亮度提示") {
            if let screen = displays.screen(for: 0) {
                osd.show(value: osd.presentation.level, on: screen)
            }
        }
        Button("打开预览窗口") {
            openWindow(id: "preview")
            NSApp.activate(ignoringOtherApps: true)
        }
        Divider()
        Button("退出 Brighten") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}
