import AppKit
import SwiftUI

struct AboutSettingsView: View {
    @Environment(BrightnessController.self) private var brightness
    @Environment(DisplayCatalog.self) private var displays
    @Environment(BrightnessInputController.self) private var input
    @State private var showsLicenses = false
    @State private var didCopy = false
    private let information = AppInformation()

    var body: some View {
        VStack(spacing: 20) {
            VStack(spacing: 6) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: Bundle.main.bundlePath))
                    .resizable().interpolation(.high)
                    .frame(width: 88, height: 88)
                    .accessibilityLabel("Brighten 应用图标")
                Text(information.name).font(.title2.bold())
                Text("版本 \(information.version) (\(information.build))")
                    .foregroundStyle(.secondary)
                Text("便捷调节每一块屏幕的亮度。")
                    .font(.callout).foregroundStyle(.secondary)
            }

            VStack(spacing: 12) {
                Link("GitHub · WhatDamon/brighten", destination: URL(string: "https://github.com/WhatDamon/brighten")!)
                HStack(spacing: 8) {
                    Text("参考项目").foregroundStyle(.secondary)
                    Link("MonitorControl", destination: URL(string: "https://github.com/MonitorControl/MonitorControl")!)
                    Text("·").foregroundStyle(.tertiary)
                    Link("Crisp", destination: URL(string: "https://github.com/didriksg/Crisp")!)
                }
                Text("并感谢 FreeDisplay 的贡献者。")
                    .font(.caption).foregroundStyle(.secondary)
                Button("开源许可…") { showsLicenses = true }
                    .buttonStyle(.link)
            }

            Divider()
            Button(didCopy ? "已复制诊断信息" : "复制诊断信息", action: copyDiagnostics)
                .accessibilityHint("复制版本、键盘授权状态和显示器调光状态，便于排查问题。")
            Text("MIT License")
                .font(.caption).foregroundStyle(.tertiary)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .sheet(isPresented: $showsLicenses) { OpenSourceLicensesView() }
        .task(id: didCopy) {
            guard didCopy else { return }
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            didCopy = false
        }
    }

    private func copyDiagnostics() {
        let text = BrightnessDiagnostics.text(brightness: brightness, displays: displays, input: input)
        NSPasteboard.general.clearContents()
        didCopy = NSPasteboard.general.setString(text, forType: .string)
    }
}

private struct OpenSourceLicensesView: View {
    @Environment(\.dismiss) private var dismiss
    private let text: String = ["LICENSE", "LICENSE-THIRD-PARTY"].compactMap { name in
        guard let url = Bundle.main.resourceURL?.appendingPathComponent(name) else { return nil }
        return try? String(contentsOf: url, encoding: .utf8)
    }.joined(separator: "\n\n")

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("开源许可").font(.headline)
            ScrollView {
                Text(text.isEmpty ? "许可文件暂不可用。" : text)
                    .font(.system(.callout, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack { Spacer(); Button("完成") { dismiss() }.keyboardShortcut(.cancelAction) }
        }
        .padding(20)
        .frame(width: 560, height: 420)
    }
}
