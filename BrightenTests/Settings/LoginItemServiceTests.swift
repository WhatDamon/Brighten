import ServiceManagement
import Testing
@testable import BrightenUI

@MainActor
struct LoginItemServiceTests {
    @Test func initializationAndRefreshReadTheSystemWithoutRegistering() {
        let manager = LoginItemFixture(status: .enabled)
        let service = LoginItemService(manager: manager)
        #expect(service.isEnabled)
        manager.status = .notRegistered
        service.refresh()
        #expect(!service.isEnabled)
        #expect(service.status == .notRegistered)
        #expect(manager.registerCalls == 0)
        #expect(manager.unregisterCalls == 0)
        #expect(manager.settingsCalls == 0)
    }

    @Test func enablingRegistersOnceAndUsesTheReturnedSystemStatus() async {
        let manager = LoginItemFixture()
        let service = LoginItemService(manager: manager)
        await service.setEnabled(true)
        #expect(service.isEnabled)
        #expect(service.status == .enabled)
        #expect(service.errorMessage == nil)
        #expect(!service.isUpdating)
        await service.setEnabled(true)
        #expect(manager.registerCalls == 1)
    }

    @Test func pendingApprovalCanBeCancelledAndNeverOpensSettingsAutomatically() async {
        let manager = LoginItemFixture()
        manager.registrationResult = .requiresApproval
        let service = LoginItemService(manager: manager)
        await service.setEnabled(true)
        #expect(service.status == .requiresApproval)
        #expect(service.isEnabled)
        #expect(manager.settingsCalls == 0)
        service.openSettings()
        #expect(manager.settingsCalls == 1)
        await service.setEnabled(false)
        #expect(service.status == .notRegistered)
        #expect(!service.isEnabled)
        #expect(manager.unregisterCalls == 1)
    }

    @Test func failedRequestsKeepTheActualStateAndCanBeRetried() async {
        let manager = LoginItemFixture()
        manager.shouldFail = true
        let service = LoginItemService(manager: manager)
        await service.setEnabled(true)
        #expect(!service.isEnabled)
        #expect(service.errorMessage != nil)
        #expect(!service.isUpdating)
        manager.shouldFail = false
        await service.setEnabled(true)
        #expect(service.isEnabled)
        #expect(service.errorMessage == nil)

        manager.shouldFail = true
        await service.setEnabled(false)
        #expect(service.isEnabled)
        #expect(service.errorMessage != nil)
        #expect(!service.isUpdating)
    }

    @Test func anExternallyApprovedOrRemovedItemIsReflectedOnRefresh() {
        let manager = LoginItemFixture(status: .requiresApproval)
        let service = LoginItemService(manager: manager)
        manager.status = .enabled
        service.refresh()
        #expect(service.status == .enabled)
        manager.status = .notFound
        service.refresh()
        #expect(service.status == .notFound)
        #expect(!service.isEnabled)
        #expect(manager.registerCalls == 0)
    }

    @Test func unregisteringRejectsOverlappingRequestsUntilCompletion() async {
        let manager = LoginItemFixture(status: .enabled)
        manager.blocksUnregister = true
        let service = LoginItemService(manager: manager)
        let disabling = Task { await service.setEnabled(false) }
        // Drain the main-actor task; the fixture suspends at the system boundary.
        for _ in 0..<20 where manager.unregisterGate == nil { await Task.yield() }
        #expect(service.isUpdating)
        #expect(service.isEnabled)
        await service.setEnabled(false)
        await service.setEnabled(true)
        manager.unregisterGate?.resume()
        await disabling.value
        #expect(!service.isUpdating)
        #expect(!service.isEnabled)
        #expect(manager.unregisterCalls == 1)
        #expect(manager.registerCalls == 0)
    }
}

@MainActor
private final class LoginItemFixture: LoginItemManaging {
    var status: SMAppService.Status
    var registrationResult: SMAppService.Status = .enabled
    var registerCalls = 0
    var unregisterCalls = 0
    var settingsCalls = 0
    var shouldFail = false
    var blocksUnregister = false
    var unregisterGate: CheckedContinuation<Void, Never>?

    init(status: SMAppService.Status = .notRegistered) { self.status = status }
    func register() throws {
        registerCalls += 1
        if shouldFail { throw Failure.unavailable }
        status = registrationResult
    }
    func unregister() async throws {
        unregisterCalls += 1
        if blocksUnregister { await withCheckedContinuation { unregisterGate = $0 } }
        if shouldFail { throw Failure.unavailable }
        status = .notRegistered
    }
    func openSettings() { settingsCalls += 1 }
    private enum Failure: Error { case unavailable }
}
