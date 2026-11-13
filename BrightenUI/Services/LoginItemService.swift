import BrightenCore
import Foundation
import Observation
import ServiceManagement

@MainActor
protocol LoginItemManaging {
    var status: SMAppService.Status { get }
    func register() throws
    func unregister() async throws
    func openSettings()
}

@MainActor
struct SystemLoginItemManager: LoginItemManaging {
    var status: SMAppService.Status { SMAppService.mainApp.status }
    func register() throws { try SMAppService.mainApp.register() }
    func unregister() async throws { try await SMAppService.mainApp.unregister() }
    func openSettings() { SMAppService.openSystemSettingsLoginItems() }
}

@MainActor
@Observable
final class LoginItemService {
    private(set) var status: SMAppService.Status
    private(set) var isUpdating = false
    private(set) var errorMessage: String?
    @ObservationIgnored private let manager: any LoginItemManaging

    var isEnabled: Bool { status == .enabled || status == .requiresApproval }

    init(manager: any LoginItemManaging = SystemLoginItemManager()) {
        self.manager = manager
        status = manager.status
    }

    func refresh() {
        guard !isUpdating else { return }
        let current = manager.status
        if current != status { errorMessage = nil }
        status = current
    }

    /// Registration changes happen only in response to the user's switch.
    /// Status is always read back; a preference flag is not evidence of success.
    func setEnabled(_ enabled: Bool) async {
        guard !isUpdating else { return }
        refresh()
        guard enabled != isEnabled else { return }
        isUpdating = true
        errorMessage = nil
        defer {
            status = manager.status
            isUpdating = false
        }
        do {
            if enabled { try manager.register() }
            else { try await manager.unregister() }
        } catch {
            errorMessage = L10n.text("Unable to update launch at login: %@", error.localizedDescription)
        }
    }

    func openSettings() { manager.openSettings() }
}
