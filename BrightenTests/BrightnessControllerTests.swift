import AppKit
import SwiftUI
import BrightenCore
import BrightenHardware
import Foundation
import Testing
@testable import BrightenUI

@MainActor
struct BrightnessControllerTests {
    @Test func automaticBrightnessRowKeepsItsSizeAcrossPendingFailedAndRecoveredReadings() async throws {
        let fixture = try Fixture()
        defer { fixture.close() }
        await fixture.hardware.setBuiltin()
        await fixture.controller.refresh()
        let harness = InputKeyHarness()
        let source = InputSourceFixture()
        let input = fixture.input(harness: harness, source: source)
        defer { input.stop() }
        input.start()

        for width: CGFloat in [268, 560] {
            let hosting = NSHostingView(rootView: AutomaticBrightnessToggle().environment(input).frame(width: width))
            hosting.layoutSubtreeIfNeeded()
            let pendingSize = hosting.fittingSize
            source.change?(nil)
            await Task.yield()
            hosting.layoutSubtreeIfNeeded()
            #expect(hosting.fittingSize == pendingSize)
            source.change?(0.5)
            await Task.yield()
            hosting.layoutSubtreeIfNeeded()
            #expect(hosting.fittingSize == pendingSize)
            #expect(pendingSize.height > 0)
        }
    }

    @Test func aNewTargetWinsOverTheRemainingStepsOfAnOldTransition() async throws {
        let fixture = try Fixture()
        defer { fixture.close() }
        await fixture.hardware.setBuiltin()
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

    @Test func functionKeysReachTheExistingHardwarePipelineInBothDirections() async throws {
        var preferences = BrightnessPreferences()
        preferences.smoothTransitions = false
        let fixture = try Fixture(preferences: preferences)
        defer { fixture.close() }
        await fixture.controller.refresh()
        let harness = InputKeyHarness()
        let input = fixture.input(harness: harness)
        defer { input.stop() }
        input.start()
        let down = try #require(BrightnessKeyEvent.decode(rawType: 10, keyCode: 122, timestamp: 1_000_000))
        #expect(harness.route?(down) == true)
        try await waitUntil { fixture.controller.devices[999]?.isWriting == false }
        #expect(await fixture.hardware.lastWrittenRaw() == 94)
        _ = harness.route?(try #require(BrightnessKeyEvent.decode(rawType: 11, keyCode: 122, timestamp: 2_000_000)))
        #expect(harness.route?(try #require(BrightnessKeyEvent.decode(rawType: 10, keyCode: 120, timestamp: 3_000_000))) == true)
        try await waitUntil { fixture.controller.devices[999]?.isWriting == false }
        #expect(await fixture.hardware.lastWrittenRaw() == 100)
    }

    @Test func aFunctionKeySendsOnlyTheFinalDDCValueWithSmoothingEnabled() async throws {
        let fixture = try Fixture()
        defer { fixture.close() }
        await fixture.controller.refresh()
        let harness = InputKeyHarness()
        let input = fixture.input(harness: harness)
        defer { input.stop() }
        input.start()

        let down = try #require(BrightnessKeyEvent.decode(rawType: 10, keyCode: 122, timestamp: 1_000_000))
        #expect(harness.route?(down) == true)
        try await waitUntil { fixture.controller.devices[999]?.isWriting == false }

        #expect(await fixture.hardware.writtenValues() == [94])
        #expect(fixture.controller.devices[999]?.confirmed?.current == 94)
        #expect(fixture.controller.devices[999]?.level == 0.94)
    }

    @Test func heldKeysAndDirectionChangesKeepOnlyTheLatestPendingDDCTarget() async throws {
        let fixture = try Fixture()
        defer { fixture.close() }
        await fixture.controller.refresh()
        let harness = InputKeyHarness()
        let input = fixture.input(harness: harness)
        defer { input.stop() }
        input.start()
        await fixture.hardware.blockNextWrite()

        #expect(harness.route?(try #require(BrightnessKeyEvent.decode(
            rawType: 10, keyCode: 122, timestamp: 1_000_000))) == true)
        try await fixture.hardware.waitForSuspendedWrite()
        for timestamp: UInt64 in [2_000_000, 3_000_000, 4_000_000] {
            #expect(harness.route?(try #require(BrightnessKeyEvent.decode(
                rawType: 10, keyCode: 122, isRepeat: true, timestamp: timestamp))) == true)
        }
        #expect(fixture.controller.devices[999]?.level == 0.75)
        _ = harness.route?(try #require(BrightnessKeyEvent.decode(
            rawType: 11, keyCode: 122, timestamp: 5_000_000)))
        #expect(harness.route?(try #require(BrightnessKeyEvent.decode(
            rawType: 10, keyCode: 120, timestamp: 6_000_000))) == true)
        #expect(fixture.controller.devices[999]?.level == 0.8125)

        await fixture.hardware.releaseWrite()
        try await waitUntil { fixture.controller.devices[999]?.isWriting == false }
        #expect(await fixture.hardware.writtenValues() == [94, 81])
        #expect(fixture.controller.devices[999]?.confirmed?.current == 81)
        #expect(fixture.controller.devices[999]?.level == 0.81)
    }

    @Test func nativeBrightnessStillUsesSmoothTransitions() async throws {
        let fixture = try Fixture()
        defer { fixture.close() }
        await fixture.hardware.setBuiltin()
        await fixture.controller.refresh()

        fixture.controller.step(.down, for: 999)
        try await waitUntil { fixture.controller.devices[999]?.isWriting == false }

        #expect(await fixture.hardware.writtenValues().count > 1)
        #expect(fixture.controller.devices[999]?.confirmed?.current == 94)
    }

    @Test func externalHDRSoftwareBrightnessStillUsesSmoothTransitionsWithoutDDC() async throws {
        let fixture = try Fixture()
        defer { fixture.close() }
        fixture.effects.mode = true
        await fixture.controller.refresh()

        fixture.controller.step(.down, for: 999)
        try await waitUntil { fixture.controller.devices[999]?.isWriting == false }

        #expect(await fixture.hardware.writtenValues().isEmpty)
        #expect(fixture.effects.applied.count > 1)
        #expect(fixture.effects.applied.last?.0 == 0.9375)
        #expect(fixture.controller.devices[999]?.level == 0.9375)
    }

    @Test func sliderTargetsAlsoAvoidIntermediateDDCWrites() async throws {
        let fixture = try Fixture()
        defer { fixture.close() }
        await fixture.controller.refresh()

        fixture.controller.setBrightness(0.2, for: 999)
        try await waitUntil { fixture.controller.devices[999]?.isWriting == false }

        #expect(await fixture.hardware.writtenValues() == [20])
        #expect(fixture.controller.devices[999]?.confirmed?.current == 20)
    }

    @Test func menuDraggingChangesHardwareAndManualBaselineWithoutShowingOSD() async throws {
        let fixture = try Fixture()
        defer { fixture.close() }
        await fixture.controller.refresh()
        var manualDisplays: [UInt32] = []
        fixture.controller.onManualAdjustment = { manualDisplays.append($0) }
        fixture.osd.show(value: 1, for: 999, previousValue: nil, maximum: 1)
        let previousShows = fixture.osd.shownValues.count

        fixture.controller.setBrightness(0.4, for: 999, feedback: .none)
        try await waitUntil { fixture.controller.devices[999]?.isWriting == false }

        #expect(await fixture.hardware.writtenValues() == [40])
        #expect(manualDisplays == [999])
        #expect(fixture.osd.shownValues.count == previousShows)
        #expect(!fixture.osd.isVisible)
    }

    @Test func menuSunButtonsStepWithoutShowingOSD() async throws {
        let fixture = try Fixture()
        defer { fixture.close() }
        await fixture.controller.refresh()

        fixture.controller.step(.down, for: 999, feedback: .none)
        try await waitUntil { fixture.controller.devices[999]?.isWriting == false }

        #expect(await fixture.hardware.writtenValues() == [94])
        #expect(fixture.osd.shownValues.isEmpty)
    }

    @Test func keyboardStepsStillShowOSDOnTheirCapturedDisplay() async throws {
        let fixture = try Fixture()
        defer { fixture.close() }
        await fixture.controller.refresh()
        let target = try #require(fixture.controller.keyboardTarget(for: 999))

        fixture.controller.step(.down, fine: false, target: target)
        try await waitUntil { fixture.controller.devices[999]?.isWriting == false }

        #expect(fixture.osd.displayID == 999)
        #expect(fixture.osd.shownValues == [0.9375])
        #expect(fixture.osd.isVisible)
    }

    @Test func aQueuedKeyCannotWriteAfterTheControllerChangesTopology() async throws {
        let fixture = try Fixture()
        defer { fixture.close() }
        await fixture.controller.refresh()
        let harness = InputKeyHarness()
        harness.deferActions = true
        let input = fixture.input(harness: harness)
        defer { input.stop() }
        input.start()
        let down = try #require(BrightnessKeyEvent.decode(rawType: 10, keyCode: 122, timestamp: 1_000_000))
        #expect(harness.route?(down) == true)
        await fixture.controller.refresh()
        for action in harness.queued { action() }
        #expect(await fixture.hardware.lastWrittenRaw() == nil)
    }

    @Test func nativeMediaPassesThroughUnlessEDRNeedsTheApplicationPipeline() async throws {
        let fixture = try Fixture()
        defer { fixture.close() }
        await fixture.hardware.setBuiltin()
        await fixture.controller.refresh()
        let harness = InputKeyHarness()
        let source = InputSourceFixture()
        let input = fixture.input(harness: harness, source: source)
        defer { input.stop() }
        input.start()
        source.change?(0.5)
        let key = try #require(BrightnessKeyEvent.decode(rawType: 14, subtype: 8,
            data1: (2 << 16) | (0x0a << 8), timestamp: 1_000_000))
        #expect(harness.route?(key) == false)
        #expect(await fixture.hardware.lastWrittenRaw() == nil)
        _ = harness.route?(try #require(BrightnessKeyEvent.decode(rawType: 14, subtype: 8,
            data1: (2 << 16) | (0x0b << 8), timestamp: 2_000_000)))
        fixture.controller.setBrightness(1, for: 999)
        try await waitUntil { fixture.controller.devices[999]?.isWriting == false }
        fixture.controller.setHDRBoost(true, for: 999)
        try await waitUntil { fixture.controller.devices[999]?.isChangingMode == false }
        try await waitUntil { fixture.controller.devices[999]?.isWriting == false }
        #expect(harness.route?(try #require(BrightnessKeyEvent.decode(rawType: 14, subtype: 8,
            data1: (2 << 16) | (0x0a << 8), timestamp: 3_000_000))) == true)
        try await waitUntil { fixture.controller.devices[999]?.isWriting == false }
        #expect(fixture.controller.devices[999]?.level == 1 + 1.0 / 16)
        #expect(fixture.effects.applied.last?.2 != nil)
    }

    @Test func softwareOnlyBuiltinControlDoesNotBecomeANativeBrightnessSource() async throws {
        var preferences = BrightnessPreferences()
        preferences.softwareDimming = .gamma
        let fixture = try Fixture(preferences: preferences)
        defer { fixture.close() }
        await fixture.hardware.setBuiltin()
        await fixture.hardware.setUnavailable()
        await fixture.controller.refresh()
        #expect(fixture.controller.devices[999]?.canControl == true)
        let harness = InputKeyHarness()
        let input = fixture.input(harness: harness)
        defer { input.stop() }
        input.start()
        #expect(input.automatic.hasBuiltin == false)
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
    let osd = FixtureOSD()
    let controller: BrightnessController
    private let defaults: UserDefaults
    private let suite = "org.damon233.brighten.controller-tests.\(UUID())"

    init(preferences: BrightnessPreferences = .init()) throws {
        defaults = try #require(UserDefaults(suiteName: suite))
        let store = BrightnessPreferencesStore(defaults: defaults)
        try store.save(preferences, uuid: "fixture-display")
        controller = BrightnessController(osd: osd,
            hardware: hardware, effects: effects, preferencesStore: store, startAutomatically: false)
    }

    func close() {
        controller.prepareForTermination()
        defaults.removePersistentDomain(forName: suite)
    }

    func input(harness: InputKeyHarness, source: InputSourceFixture = .init()) -> BrightnessInputController {
        BrightnessInputController(brightness: controller, displays: DisplayCatalog(), defaults: defaults,
            source: source, keyboardDependencies: harness.dependencies, pointer: { 999 }, automaticallyPoll: false)
    }
}

private enum FixtureError: Error { case timeout, failedWrite }

@MainActor
private final class FixtureOSD: BrightnessOSDProviding {
    var displayID: UInt32?
    var isVisible = false
    var onLevelChange: (@MainActor (UInt32, Double) -> Void)?
    var shownValues: [Double] = []

    func show(value: Double, for displayID: UInt32, previousValue: Double?, maximum: Double) {
        self.displayID = displayID
        isVisible = true
        shownValues.append(value)
    }
    func update(value: Double) {}
    func hide() { isVisible = false; displayID = nil }
}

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
    private var builtin = false

    func scan() -> [HardwareDisplay] {
        [HardwareDisplay(id: 999, name: "Fixture", uuid: "fixture-display", isBuiltin: builtin,
                         signature: "fixture", backend: available ? (builtin ? .apple : .ddc) : .unavailable,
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
    func setBuiltin() { builtin = true }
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
    func writtenValues() -> [UInt16] { writes }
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
    var failNextEnable = false
    /// Simulates the private framework lookup failing, independently of what the
    /// disable path actually managed to restore.
    var modeUnreadable = false
    var mode: Bool? = false
    var shouldBlockRestoration = false
    var restorationGate: CheckedContinuation<Void, Never>?
    func hdrCapability(for displayID: UInt32, isBuiltin: Bool) -> DisplayHDRCapability {
        .init(canBoost: true, requiresModeSwitch: true, reason: nil)
    }
    func enableHDR(for displayID: UInt32, isBuiltin: Bool) async throws {
        enableCount += 1
        if failNextEnable { failNextEnable = false; throw FixtureError.failedWrite }
        mode = true
    }
    func disableHDR(for displayID: UInt32) async throws {
        if failNextDisable { failNextDisable = false; throw FixtureError.failedWrite }
        mode = false
    }
    func currentHeadroom(for displayID: UInt32) -> Double { 4 }
    func hdrMode(for displayID: UInt32) -> Bool? { modeUnreadable ? nil : mode }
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

@MainActor
private final class InputKeyHarness {
    var route: (@MainActor (BrightnessKeyEvent) -> Bool)?
    var queued: [@MainActor () -> Void] = []
    var deferActions = false
    var dependencies: BrightnessKeyDependencies {
        .init(isTrusted: { true }, requestTrust: {},
              makeTap: { [weak self] route, _ in self?.route = route; return InputTapFixture() },
              schedule: { _, _ in InputCancellationFixture() },
              observeResume: { _ in InputCancellationFixture() },
              enqueue: { [weak self] action in
                  if self?.deferActions == true { self?.queued.append(action) } else { action() }
              }, now: { 0 })
    }
}

@MainActor
private final class InputTapFixture: BrightnessKeyTap {
    private(set) var isEnabled = true
    func cancel() { isEnabled = false }
}

@MainActor
private final class InputCancellationFixture: BrightnessKeyCancellation {
    func cancel() {}
}

@MainActor
private final class InputSourceFixture: AutoBrightnessMonitoring {
    var change: (@MainActor @Sendable (Double?) -> Void)?
    func observe(displayID: UInt32, identity: String, change: @escaping @MainActor @Sendable (Double?) -> Void) {
        self.change = change
    }
    func poll() async {}
    func stop() { change = nil }
}
