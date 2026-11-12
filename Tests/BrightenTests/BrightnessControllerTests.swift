import AppKit
import BrightenCore
import BrightenHardware
import Foundation
import Testing
@testable import Brighten

@MainActor
struct BrightnessControllerTests {
    @Test func aNewTargetWinsOverTheRemainingStepsOfAnOldTransition() async throws {
        let fixture = try Fixture()
        defer { fixture.close() }
        await fixture.controller.refresh()
        await fixture.hardware.blockNextWrite()
        fixture.controller.setBrightness(0.2, for: 999)
        try await fixture.hardware.waitForSuspendedWrite()
        fixture.controller.setBrightness(0.8, for: 999)
        await fixture.hardware.releaseWrite()
        try await waitUntil { fixture.controller.devices[999]?.isWriting == false }
        #expect(fixture.controller.devices[999]?.confirmed?.current == 80)
        #expect(fixture.controller.devices[999]?.level == 0.8)
        #expect(await fixture.hardware.lastWrittenRaw() == 80)
    }

    @Test func changingACurveWaitsForAnInflightHardwareCallThenUsesFreshReadback() async throws {
        var preferences = BrightnessPreferences()
        preferences.smoothTransitions = false
        let fixture = try Fixture(preferences: preferences)
        defer { fixture.close() }
        await fixture.controller.refresh()
        await fixture.hardware.blockNextWrite()
        fixture.controller.setBrightness(0.25, for: 999)
        try await fixture.hardware.waitForSuspendedWrite()
        preferences.curve = 2
        fixture.controller.setPreferences(preferences, for: 999)
        #expect(fixture.controller.devices[999]?.isChangingMode == true)
        await fixture.hardware.releaseWrite()
        try await waitUntil { fixture.controller.devices[999]?.isChangingMode == false }
        #expect(fixture.controller.devices[999]?.confirmed?.current == 25)
        #expect(fixture.controller.devices[999]?.level == 0.5)
        #expect(fixture.effects.applied.isEmpty)
    }

    @Test func failedHardwareWritesNeverActivateSoftwareDimming() async throws {
        var preferences = BrightnessPreferences()
        preferences.softwareDimming = .gamma
        preferences.smoothTransitions = false
        let fixture = try Fixture(preferences: preferences)
        defer { fixture.close() }
        await fixture.controller.refresh()
        await fixture.hardware.failNextWrite()
        fixture.controller.setBrightness(0.05, for: 999)
        try await waitUntil { fixture.controller.devices[999]?.isWriting == false }
        #expect(fixture.effects.applied.isEmpty)
        #expect(fixture.controller.devices[999]?.error != nil)
        #expect(fixture.controller.devices[999]?.level == 1)
    }

    @Test func HDRWaitsForCancelledHardwareWorkBeforeChangingTheMode() async throws {
        let fixture = try Fixture()
        defer { fixture.close() }
        await fixture.controller.refresh()
        await fixture.hardware.blockNextWrite()
        fixture.controller.setBrightness(0.2, for: 999)
        try await fixture.hardware.waitForSuspendedWrite()
        fixture.controller.setHDRBoost(true, for: 999)
        #expect(fixture.effects.enableCount == 0)
        await fixture.hardware.releaseWrite()
        try await waitUntil { fixture.controller.devices[999]?.isChangingMode == false }
        #expect(fixture.effects.enableCount == 1)
        #expect(fixture.controller.devices[999]?.hdrBoostEnabled == true)
        #expect(fixture.controller.devices[999]?.maximumLevel == 2)
        try await waitUntil { fixture.controller.devices[999]?.isWriting == false }
        #expect(fixture.controller.devices[999]?.error == nil)
    }

    @Test func softwareLayerFailureKeepsTheVerifiedHardwareValueAndReportsTheFailure() async throws {
        var preferences = BrightnessPreferences()
        preferences.smoothTransitions = false
        preferences.softwareDimming = .gamma
        let fixture = try Fixture(preferences: preferences)
        defer { fixture.close() }
        await fixture.controller.refresh()
        fixture.effects.failNextApply = true
        fixture.controller.setBrightness(0.075, for: 999)
        try await waitUntil { fixture.controller.devices[999]?.isWriting == false }
        #expect(fixture.controller.devices[999]?.confirmed?.current == 8)
        #expect(fixture.controller.devices[999]?.level == 0.08)
        #expect(fixture.controller.devices[999]?.error != nil)
        #expect(fixture.controller.devices[999]?.hasSoftwareOutput == false)
    }

    @Test func startupOnlyReadsEvenWhenSoftwareDimmingWasSaved() async throws {
        var preferences = BrightnessPreferences()
        preferences.softwareDimming = .gamma
        let fixture = try Fixture(preferences: preferences)
        defer { fixture.close() }
        await fixture.controller.refresh()
        #expect(await fixture.hardware.lastWrittenRaw() == nil)
        #expect(fixture.effects.applied.isEmpty)
        #expect(fixture.effects.enableCount == 0)
        #expect(fixture.controller.devices[999]?.hdrBoostEnabled == false)
    }

    @Test func failureOfAnOldWriteDoesNotDiscardANewerRequestedTarget() async throws {
        let fixture = try Fixture()
        defer { fixture.close() }
        await fixture.controller.refresh()
        await fixture.hardware.blockNextWrite()
        await fixture.hardware.failNextWrite()
        fixture.controller.setBrightness(0.2, for: 999)
        try await fixture.hardware.waitForSuspendedWrite()
        fixture.controller.setBrightness(0.8, for: 999)
        await fixture.hardware.releaseWrite()
        try await waitUntil { fixture.controller.devices[999]?.isWriting == false }
        #expect(fixture.controller.devices[999]?.confirmed?.current == 80)
        #expect(fixture.controller.devices[999]?.level == 0.8)
        #expect(fixture.controller.devices[999]?.error == nil)
    }

    @Test func softwareOnlyFailureReportsTheRestoredBaselineRatherThanOldDimming() async throws {
        var preferences = BrightnessPreferences()
        preferences.smoothTransitions = false
        preferences.softwareDimming = .gamma
        let fixture = try Fixture(preferences: preferences)
        defer { fixture.close() }
        await fixture.hardware.setUnavailable()
        await fixture.controller.refresh()
        fixture.controller.setBrightness(0.2, for: 999)
        try await waitUntil { fixture.controller.devices[999]?.isWriting == false }
        #expect(fixture.controller.devices[999]?.level == 0.2)
        fixture.effects.failNextApply = true
        fixture.controller.setBrightness(0.3, for: 999)
        try await waitUntil { fixture.controller.devices[999]?.isWriting == false }
        #expect(fixture.controller.devices[999]?.level == 1)
        #expect(fixture.controller.devices[999]?.hasSoftwareOutput == false)
        #expect(fixture.controller.devices[999]?.error != nil)
    }

    @Test func aWriteThatChangesHardwareButFailsVerificationAdoptsTheFreshReading() async throws {
        var preferences = BrightnessPreferences()
        preferences.smoothTransitions = false
        let fixture = try Fixture(preferences: preferences)
        defer { fixture.close() }
        await fixture.controller.refresh()
        await fixture.hardware.failAfterChangingNextWrite()
        fixture.controller.setBrightness(0.5, for: 999)
        try await waitUntil { fixture.controller.devices[999]?.isWriting == false }
        #expect(fixture.controller.devices[999]?.confirmed?.current == 49)
        #expect(fixture.controller.devices[999]?.level == 0.49)
        #expect(fixture.effects.applied.isEmpty)
        #expect(fixture.controller.devices[999]?.error != nil)
    }

    @Test func aPartialHDRDisableBlocksBrightnessUntilExplicitRecoverySucceeds() async throws {
        let fixture = try Fixture()
        defer { fixture.close() }
        await fixture.controller.refresh()
        fixture.controller.setHDRBoost(true, for: 999)
        try await waitUntil { fixture.controller.devices[999]?.isChangingMode == false }
        try await waitUntil { fixture.controller.devices[999]?.isWriting == false }
        fixture.effects.failNextDisable = true
        fixture.controller.setHDRBoost(false, for: 999)
        try await waitUntil { fixture.controller.devices[999]?.isChangingMode == false }
        #expect(fixture.controller.devices[999]?.hdrBoostEnabled == false)
        #expect(fixture.controller.devices[999]?.needsHDRRecovery == true)
        #expect(fixture.controller.devices[999]?.canControl == false)
        let before = await fixture.hardware.lastWrittenRaw()
        fixture.controller.setBrightness(0.4, for: 999)
        #expect(await fixture.hardware.lastWrittenRaw() == before)
        fixture.controller.setHDRBoost(false, for: 999)
        try await waitUntil { fixture.controller.devices[999]?.isChangingMode == false }
        #expect(fixture.controller.devices[999]?.needsHDRRecovery == false)
        #expect(fixture.controller.devices[999]?.canControl == true)
        try await waitUntil { fixture.controller.devices[999]?.isWriting == false }
    }

    @Test func anExternalAlreadyInHDRStartsAtTheSoftwareBaselineAndNeverWritesDDC() async throws {
        var preferences = BrightnessPreferences()
        preferences.smoothTransitions = false
        let fixture = try Fixture(preferences: preferences)
        defer { fixture.close() }
        await fixture.hardware.setCurrent(30)
        fixture.effects.mode = true
        await fixture.controller.refresh()
        #expect(fixture.controller.devices[999]?.level == 1)
        #expect(fixture.controller.devices[999]?.confirmed?.current == 30)
        fixture.controller.setBrightness(0.4, for: 999)
        try await waitUntil { fixture.controller.devices[999]?.isWriting == false }
        #expect(await fixture.hardware.lastWrittenRaw() == nil)
        #expect(fixture.effects.applied.last?.0 == 0.4)
        fixture.effects.failNextApply = true
        fixture.controller.setBrightness(0.5, for: 999)
        try await waitUntil { fixture.controller.devices[999]?.isWriting == false }
        #expect(fixture.controller.devices[999]?.level == 1)
    }

    @Test func unknownHDRModeBlocksDDCAndPreservesTheRecoveryError() async throws {
        let fixture = try Fixture()
        defer { fixture.close() }
        fixture.effects.mode = true
        await fixture.controller.refresh()
        fixture.effects.mode = nil
        await fixture.controller.synchronizeHDRModes()
        #expect(fixture.controller.devices[999]?.needsHDRRecovery == true)
        let error = fixture.controller.devices[999]?.error
        await fixture.controller.synchronizeReadings()
        #expect(fixture.controller.devices[999]?.error == error)
        fixture.controller.setBrightness(0.4, for: 999)
        #expect(await fixture.hardware.lastWrittenRaw() == nil)
    }

    @Test func returningToSDRAdoptsAFreshHardwareReading() async throws {
        let fixture = try Fixture()
        defer { fixture.close() }
        await fixture.hardware.setCurrent(30)
        fixture.effects.mode = true
        await fixture.controller.refresh()
        fixture.effects.mode = false
        await fixture.controller.synchronizeHDRModes()
        #expect(fixture.controller.devices[999]?.level == 0.3)
        #expect(fixture.controller.devices[999]?.externalHDRActive == false)
    }

    @Test func shutdownBlocksNewBrightnessModeAndRefreshWorkWhileRestorationWaits() async throws {
        let fixture = try Fixture()
        defer { fixture.close() }
        await fixture.controller.refresh()
        fixture.effects.shouldBlockRestoration = true
        let shutdown = Task { await fixture.controller.terminateRestoringEffects() }
        try await waitUntil { fixture.effects.restorationGate != nil }
        fixture.controller.setBrightness(0.4, for: 999)
        fixture.controller.setHDRBoost(true, for: 999)
        await fixture.controller.refresh()
        await fixture.controller.synchronizeReadings()
        await fixture.controller.synchronizeHDRModes()
        #expect(fixture.effects.enableCount == 0)
        #expect(fixture.effects.applied.isEmpty)
        #expect(await fixture.hardware.lastWrittenRaw() == nil)
        #expect(fixture.controller.isLoading)
        fixture.effects.restorationGate?.resume()
        fixture.effects.restorationGate = nil
        await shutdown.value
    }

    @Test func changingACurveInExternalHDRKeepsTheRestoredSoftwareBaseline() async throws {
        let fixture = try Fixture()
        defer { fixture.close() }
        await fixture.hardware.setCurrent(30)
        fixture.effects.mode = true
        await fixture.controller.refresh()
        var preferences = BrightnessPreferences()
        preferences.curve = 2
        fixture.controller.setPreferences(preferences, for: 999)
        try await waitUntil { fixture.controller.devices[999]?.isChangingMode == false }
        #expect(fixture.controller.devices[999]?.level == 1)
        #expect(fixture.controller.devices[999]?.confirmed?.current == 30)
    }

    @Test func aFailedModeReadCannotOverwriteANewTopology() async throws {
        let fixture = try Fixture()
        defer { fixture.close() }
        fixture.effects.mode = true
        await fixture.controller.refresh()
        await fixture.hardware.blockAndFailNextRead()
        fixture.effects.mode = false
        let oldRead = Task { await fixture.controller.synchronizeHDRModes() }
        try await fixture.hardware.waitForSuspendedRead()
        await fixture.controller.refresh()
        await fixture.hardware.releaseRead()
        await oldRead.value
        #expect(fixture.controller.devices[999]?.error == nil)
        #expect(fixture.controller.devices[999]?.needsHDRRecovery == false)
        #expect(fixture.controller.devices[999]?.isChangingMode == false)
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(3))
        while !condition() {
            guard ContinuousClock.now < deadline else { throw FixtureError.timeout }
            try await Task.sleep(for: .milliseconds(2))
        }
    }
}

@MainActor
private final class Fixture {
    let hardware = FixtureHardware()
    let effects = FixtureEffects()
    let controller: BrightnessController
    private let defaults: UserDefaults
    private let suite = "dev.brighten.controller-tests.\(UUID())"

    init(preferences: BrightnessPreferences = .init()) throws {
        defaults = try #require(UserDefaults(suiteName: suite))
        let store = BrightnessPreferencesStore(defaults: defaults)
        try store.save(preferences, uuid: "fixture-display")
        controller = BrightnessController(osd: OSDController(), displays: DisplayCatalog(),
            hardware: hardware, effects: effects, preferencesStore: store, startAutomatically: false)
    }

    func close() {
        controller.prepareForTermination()
        defaults.removePersistentDomain(forName: suite)
    }
}

private enum FixtureError: Error { case timeout, failedWrite }

private actor FixtureHardware: BrightnessHardwareProviding {
    private var current: UInt16 = 100
    private var shouldBlock = false
    private var shouldFail = false
    private var gate: CheckedContinuation<Void, Never>?
    private var writes: [UInt16] = []
    private var available = true
    private var failAfterChanging = false
    private var blockRead = false
    private var readGate: CheckedContinuation<Void, Never>?

    func scan() -> [HardwareDisplay] {
        [HardwareDisplay(id: 999, name: "Fixture", uuid: "fixture-display", isBuiltin: false,
                         signature: "fixture", backend: available ? .ddc : .unavailable,
                         reading: available ? try? DDCBrightnessReading(current: current, maximum: 100) : nil, error: nil)]
    }
    func read(displayID: UInt32) async throws -> DDCBrightnessReading {
        if blockRead {
            blockRead = false
            await withCheckedContinuation { readGate = $0 }
            throw FixtureError.failedWrite
        }
        return try DDCBrightnessReading(current: current, maximum: 100)
    }
    func write(displayID: UInt32, level: Double) async throws -> DDCBrightnessReading {
        if shouldBlock {
            shouldBlock = false
            await withCheckedContinuation { gate = $0 }
        }
        if shouldFail { shouldFail = false; throw FixtureError.failedWrite }
        if failAfterChanging {
            failAfterChanging = false
            current = UInt16((level * 100).rounded()) - 1
            throw DDCError.verificationFailed(expected: current + 1, actual: current)
        }
        current = UInt16((level * 100).rounded())
        writes.append(current)
        return try DDCBrightnessReading(current: current, maximum: 100)
    }
    func blockNextWrite() { shouldBlock = true }
    func setUnavailable() { available = false }
    func setCurrent(_ value: UInt16) { current = value }
    func failNextWrite() { shouldFail = true }
    func failAfterChangingNextWrite() { failAfterChanging = true }
    func blockAndFailNextRead() { blockRead = true }
    func releaseRead() { readGate?.resume(); readGate = nil }
    func waitForSuspendedRead() async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(3))
        while readGate == nil {
            guard ContinuousClock.now < deadline else { throw FixtureError.timeout }
            try await Task.sleep(for: .milliseconds(2))
        }
    }
    func releaseWrite() { gate?.resume(); gate = nil }
    func lastWrittenRaw() -> UInt16? { writes.last }
    func waitForSuspendedWrite() async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(3))
        while gate == nil {
            guard ContinuousClock.now < deadline else { throw FixtureError.timeout }
            try await Task.sleep(for: .milliseconds(2))
        }
    }
}

@MainActor
private final class FixtureEffects: BrightnessEffectsProviding {
    var applied: [(Double?, Double?, Double?)] = []
    var enableCount = 0
    var failNextApply = false
    var failNextDisable = false
    var mode: Bool? = false
    var shouldBlockRestoration = false
    var restorationGate: CheckedContinuation<Void, Never>?
    func hdrCapability(for displayID: UInt32, isBuiltin: Bool) -> DisplayHDRCapability {
        .init(canBoost: true, requiresModeSwitch: true, reason: nil)
    }
    func enableHDR(for displayID: UInt32, isBuiltin: Bool) async throws { enableCount += 1; mode = true }
    func disableHDR(for displayID: UInt32) async throws {
        if failNextDisable { failNextDisable = false; throw FixtureError.failedWrite }
        mode = false
    }
    func currentHeadroom(for displayID: UInt32) -> Double { 4 }
    func hdrMode(for displayID: UInt32) -> Bool? { mode }
    func apply(displayID: UInt32, gammaFactor: Double?, shadeOpacity: Double?, edrFactor: Double?) throws {
        if failNextApply { failNextApply = false; throw FixtureError.failedWrite }
        applied.append((gammaFactor, shadeOpacity, edrFactor))
    }
    func restore(displayID: UInt32) throws {}
    func restoreAll() -> [String] { [] }
    func restoreAllAndWait() async -> [String] {
        if shouldBlockRestoration {
            shouldBlockRestoration = false
            await withCheckedContinuation { restorationGate = $0 }
        }
        return []
    }
}
