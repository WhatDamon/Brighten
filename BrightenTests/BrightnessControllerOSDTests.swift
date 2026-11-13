import AppKit
import SwiftUI
import BrightenCore
import BrightenHardware
import Foundation
import Testing
@testable import BrightenUI

@MainActor
// OSD feedback and smoothing
struct BrightnessControllerOSDTests {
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

    private func waitUntil(_ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(3))
        while !condition() {
            guard ContinuousClock.now < deadline else { throw FixtureError.timeout }
            try await Task.sleep(for: .milliseconds(2))
        }
    }
}
