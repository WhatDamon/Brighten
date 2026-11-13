import AppKit
import SwiftUI
import BrightenCore
import BrightenHardware
import Foundation
import Testing
@testable import BrightenUI

@MainActor
// Brightness writes, transitions and software layers
struct BrightnessControllerWriteTests {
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

    private func waitUntil(_ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(3))
        while !condition() {
            guard ContinuousClock.now < deadline else { throw FixtureError.timeout }
            try await Task.sleep(for: .milliseconds(2))
        }
    }
}
