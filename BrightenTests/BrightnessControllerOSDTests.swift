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
    @Test func firstHorizontalPresentationKeepsItsSurfaceInsideThePanel() async throws {
        guard #available(macOS 26.0, *) else { return }
        _ = NSApplication.shared
        let screen = try #require(NSScreen.screens.first)
        for appearance in [OSDAppearance.system, .tahoe] {
            let osd = OSDController(appearance: appearance)
            defer { osd.hide() }
            osd.show(value: 0.5, on: screen)
            let panel = try #require(NSApp.windows.first {
                $0.isVisible && $0.title == L10n.text("Brightness indicator")
            })
            let content = try #require(panel.contentView)
            for _ in 0..<8 {
                try await Task.sleep(for: .milliseconds(20))
                let surface = try #require(content.layer?.sublayers?.first)
                let frame = surface.frame
                #expect(frame.minX >= 0)
                #expect(frame.minY >= 0)
                #expect(frame.maxX <= content.bounds.width)
                #expect(frame.maxY <= content.bounds.height)
            }
        }
    }

    @Test func horizontalStylesDoNotExpandBeneathAStationaryPointer() throws {
        guard #available(macOS 26.0, *) else { return }
        _ = NSApplication.shared
        let screen = try #require(NSScreen.screens.first)
        for appearance in [OSDAppearance.system, .tahoe] {
            let osd = OSDController(appearance: appearance)
            defer { osd.hide() }
            osd.show(value: 0.5, on: screen)
            osd.setHovered(true)
            #expect(!osd.presentation.isHovered)
        }
    }

    @Test func accessibilityAdjustmentsUseLogicalStepsAndThePresentedDisplay() throws {
        guard #available(macOS 26.0, *) else { return }
        _ = NSApplication.shared
        let screen = try #require(NSScreen.screens.first)
        for appearance in [OSDAppearance.system, .tahoe] {
            let osd = OSDController(appearance: appearance)
            defer { osd.hide() }
            var changes: [(UInt32, Double)] = []
            osd.onLevelChange = { changes.append(($0, $1)) }
            osd.show(value: 1.5, on: screen, maximum: 2)
            #expect(osd.presentation.accessibilityValue == 1.5.formatted(.percent.precision(.fractionLength(0))))
            osd.adjustAccessibility(.increment)
            osd.adjustAccessibility(.decrement)
            #expect(changes.map(\.0) == [screen.displayID, screen.displayID])
            #expect(changes.map(\.1) == [1.5625, 1.4375])
            osd.update(value: 0)
            osd.adjustAccessibility(.decrement)
            #expect(changes.last?.1 == 0)
            osd.hide()
            osd.adjustAccessibility(.increment)
            #expect(changes.count == 3)
        }
    }

    @Test func accessibilityFocusKeepsTheOSDAliveUntilFocusLeaves() async throws {
        guard #available(macOS 26.0, *) else { return }
        _ = NSApplication.shared
        let screen = try #require(NSScreen.screens.first)
        let osd = OSDController(appearance: .tahoe)
        defer { osd.hide() }
        osd.show(value: 0.5, on: screen)
        osd.setAccessibilityFocused(true)
        try await Task.sleep(for: .milliseconds(1100))
        #expect(osd.isVisible)
        #expect(!osd.presentation.isHovered)
        osd.setAccessibilityFocused(false)
        let deadline = ContinuousClock.now.advanced(by: .seconds(2))
        while osd.isVisible, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(!osd.isVisible)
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

    private func waitUntil(_ condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(3))
        while !condition() {
            guard ContinuousClock.now < deadline else { throw FixtureError.timeout }
            try await Task.sleep(for: .milliseconds(2))
        }
    }
}
