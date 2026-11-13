import AppKit
import SwiftUI
import BrightenCore
import BrightenHardware
import Foundation
import Testing
@testable import BrightenUI

@MainActor
// HDR activation, recovery and topology
struct BrightnessControllerHDRTests {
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

    /// Recovery must work even when the HDR mode cannot be read: disableHDR has already
    /// restored the SDR calibration, so treating the unreadable mode as a failure would
    /// leave the display permanently uncontrollable (the reason it needs recovery).

    @Test func recoverySucceedsWhenTheHDRModeStaysUnreadable() async throws {
        let fixture = try Fixture()
        defer { fixture.close() }
        fixture.effects.mode = true
        await fixture.controller.refresh()
        fixture.effects.modeUnreadable = true
        await fixture.controller.synchronizeHDRModes()
        #expect(fixture.controller.devices[999]?.needsHDRRecovery == true)
        #expect(fixture.controller.devices[999]?.canControl == false)

        fixture.controller.setHDRBoost(false, for: 999)
        try await waitUntil { fixture.controller.devices[999]?.isChangingMode == false }
        #expect(fixture.effects.mode == false)
        #expect(fixture.controller.devices[999]?.needsHDRRecovery == false)
        #expect(fixture.controller.devices[999]?.canControl == true)

        let before = await fixture.hardware.lastWrittenRaw()
        fixture.controller.setBrightness(0.4, for: 999)
        try await waitUntil { fixture.controller.devices[999]?.isWriting == false }
        #expect(await fixture.hardware.lastWrittenRaw() != before)
    }

    /// A failed activation must not keep the toggle disabled once the user recovers,
    /// otherwise "Restore display settings" clears canControl but leaves the control
    /// greyed out until the app is relaunched.

    @Test func aSuccessfulRecoveryClearsTheRecordedActivationFailure() async throws {
        let fixture = try Fixture()
        defer { fixture.close() }
        await fixture.controller.refresh()
        fixture.effects.failNextEnable = true
        fixture.controller.setHDRBoost(true, for: 999)
        try await waitUntil { fixture.controller.devices[999]?.isChangingMode == false }
        #expect(fixture.controller.devices[999]?.needsHDRRecovery == true)
        #expect(fixture.controller.devices[999]?.hdrFailureReason != nil)

        fixture.controller.setHDRBoost(false, for: 999)
        try await waitUntil { fixture.controller.devices[999]?.isChangingMode == false }
        #expect(fixture.controller.devices[999]?.needsHDRRecovery == false)
        #expect(fixture.controller.devices[999]?.hdrFailureReason == nil)

        let enablesBefore = fixture.effects.enableCount
        fixture.controller.setHDRBoost(true, for: 999)
        try await waitUntil { fixture.controller.devices[999]?.isChangingMode == false }
        #expect(fixture.effects.enableCount == enablesBefore + 1)
        #expect(fixture.controller.devices[999]?.hdrBoostEnabled == true)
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

    private func waitUntil(_ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(3))
        while !condition() {
            guard ContinuousClock.now < deadline else { throw FixtureError.timeout }
            try await Task.sleep(for: .milliseconds(2))
        }
    }
}
