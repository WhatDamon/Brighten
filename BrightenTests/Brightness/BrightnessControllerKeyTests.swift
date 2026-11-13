import AppKit
import SwiftUI
import BrightenCore
import BrightenHardware
import Foundation
import Testing
@testable import BrightenUI

@MainActor
// Keyboard and native input routing
struct BrightnessControllerKeyTests {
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
        #expect(fixture.controller.devices[999]?.level == 0.9375)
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
        #expect(fixture.controller.devices[999]?.level == 0.8125)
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
