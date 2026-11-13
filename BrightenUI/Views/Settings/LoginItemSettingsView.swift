import AppKit
import BrightenCore
import SwiftUI

struct LoginItemSettingsView: View {
    @Environment(LoginItemService.self) private var loginItem

    var body: some View {
        Toggle(L10n.text("Launch Brighten at login"), isOn: Binding(
            get: { loginItem.isEnabled },
            set: { enabled in Task { await loginItem.setEnabled(enabled) } }
        ))
        .disabled(loginItem.isUpdating)
        .help(L10n.text("Start Brighten quietly in the background when you log in to your Mac."))

        if loginItem.isUpdating {
            ProgressView(L10n.text("Updating login item…"))
                .controlSize(.small)
        } else if loginItem.status == .requiresApproval {
            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.text("Approval is required in System Settings before Brighten can launch at login."))
                    .font(.caption).foregroundStyle(.secondary)
                Button(L10n.text("Open Login Items Settings…")) { loginItem.openSettings() }
            }
        } else if loginItem.status == .notFound {
            Text(L10n.text("Launch at login is unavailable for this copy of Brighten."))
                .font(.caption).foregroundStyle(.secondary)
        }

        if let error = loginItem.errorMessage {
            Text(error)
                .font(.caption).foregroundStyle(.secondary)
                .textSelection(.enabled)
        }
    }
}
