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
    @Test func verifiedKeyboardStopsKeepTheOSDOnWholeSegments() async throws {
        let fixture = try Fixture()
        defer { fixture.close() }
        await fixture.controller.refresh()
        for stop in stride(from: 15, through: 0, by: -1) {
            fixture.controller.step(.down, for: 999)
            try await waitUntil { fixture.controller.devices[999]?.isWriting == false }
            let logical = Double(stop) / 16
            #expect(fixture.controller.devices[999]?.level == logical)
            #expect(fixture.osd.updatedValues.last == logical)
        }
        #expect(await fixture.hardware.writtenValues() == [94, 88, 81, 75, 69, 63, 56, 50, 44, 38, 31, 25, 19, 13, 6, 0])
        for stop in 1...16 {
            fixture.controller.step(.up, for: 999)
            try await waitUntil { fixture.controller.devices[999]?.isWriting == false }
            #expect(fixture.controller.devices[999]?.level == Double(stop) / 16)
        }
    }

    @Test func fineKeyboardStopsSurviveHardwareAndNativeReadback() async throws {
        var preferences = BrightnessPreferences()
        preferences.smoothTransitions = false
        let fixture = try Fixture(preferences: preferences)
        defer { fixture.close() }
        await fixture.hardware.setBuiltin()
        await fixture.controller.refresh()
        fixture.controller.step(.down, fine: true, for: 999)
        try await waitUntil { fixture.controller.devices[999]?.isWriting == false }
        #expect(fixture.controller.devices[999]?.level == 63.0 / 64)
        #expect(fixture.controller.devices[999]?.confirmed?.current == 98)
        await fixture.controller.synchronizeReadings()
        #expect(fixture.controller.devices[999]?.level == 63.0 / 64)
        fixture.controller.adoptNativeBrightness(0.98, for: 999)
        #expect(fixture.controller.devices[999]?.level == 63.0 / 64)
        fixture.controller.step(.down, fine: true, for: 999)
        try await waitUntil { fixture.controller.devices[999]?.isWriting == false }
        #expect(fixture.controller.devices[999]?.level == 62.0 / 64)
        await fixture.hardware.setCurrent(70)
        await fixture.controller.synchronizeReadings()
        #expect(fixture.controller.devices[999]?.level == 0.7)
        fixture.controller.adoptNativeBrightness(0.6, for: 999)
        #expect(fixture.controller.devices[999]?.level == 0.6)
    }

    @Test func curvedKeyboardTargetsKeepTheirLogicalPositionAfterVerification() async throws {
        var preferences = BrightnessPreferences()
        preferences.curve = 2
        preferences.smoothTransitions = false
        let fixture = try Fixture(preferences: preferences)
        defer { fixture.close() }
        await fixture.controller.refresh()
        fixture.controller.step(.down, for: 999)
        try await waitUntil { fixture.controller.devices[999]?.isWriting == false }
        #expect(fixture.controller.devices[999]?.confirmed?.current == 88)
        #expect(fixture.controller.devices[999]?.level == 15.0 / 16)
        #expect(fixture.osd.updatedValues.last == 15.0 / 16)
        await fixture.controller.synchronizeReadings()
        #expect(fixture.controller.devices[999]?.level == 15.0 / 16)
    }

    @Test func firstHorizontalPresentationKeepsItsSurfaceInsideThePanel() async throws {
        guard #available(macOS 26.0, *) else { return }
        _ = NSApplication.shared
        let screen = try #require(NSScreen.screens.first)
        for appearance in [OSDAppearance.system, .tahoe] {
            let osd = OSDController(appearance: appearance)
            defer { osd.hide() }
            let existingWindows = Set(NSApp.windows.map(\.windowNumber))
            osd.show(value: 0.5, on: screen)
            let panel = try #require(NSApp.windows.first {
                !existingWindows.contains($0.windowNumber) && $0.title == L10n.text("Brightness indicator")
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
