import AppKit
import BrightenCore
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
                    .accessibilityLabel(L10n.text("Brighten app icon"))
                Text(information.name).font(.title2.bold())
                Text(L10n.text("Version %@ (%@)", information.version, information.build))
                    .foregroundStyle(.secondary)
                Text(L10n.text("Easy brightness control for every display."))
                    .font(.callout).foregroundStyle(.secondary)
            }

            VStack(spacing: 12) {
                Link("GitHub · WhatDamon/brighten", destination: URL(string: "https://github.com/WhatDamon/brighten")!)
                HStack(spacing: 8) {
                    Text(L10n.text("Inspired by")).foregroundStyle(.secondary)
                    Link("MonitorControl", destination: URL(string: "https://github.com/MonitorControl/MonitorControl")!)
                    Text("·").foregroundStyle(.tertiary)
                    Link("Crisp", destination: URL(string: "https://github.com/didriksg/Crisp")!)
                }
                Text(L10n.text("With thanks to the FreeDisplay contributors."))
                    .font(.caption).foregroundStyle(.secondary)
                Button(L10n.text("Open-source licenses…")) { showsLicenses = true }
                    .buttonStyle(.link)
            }

            Divider()
            Button(didCopy ? L10n.text("Diagnostics copied") : L10n.text("Copy diagnostics"), action: copyDiagnostics)
                .accessibilityHint(L10n.text("Copy the version, keyboard permission status, and display brightness state for troubleshooting."))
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
            Text(L10n.text("Open-source licenses")).font(.headline)
            ScrollView {
                Text(text.isEmpty ? L10n.text("License files are unavailable.") : text)
                    .font(.system(.callout, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack { Spacer(); Button(L10n.text("Done")) { dismiss() }.keyboardShortcut(.cancelAction) }
        }
        .padding(20)
        .frame(width: 560, height: 420)
    }
}
