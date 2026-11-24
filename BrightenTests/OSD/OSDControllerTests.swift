import AppKit
import BrightenCore
import SwiftUI
import Testing
@testable import BrightenUI

@MainActor
struct OSDControllerTests {
    @Test func menuBarVisibilityUsesOnlyAnOnscreenStripOnTheTargetDisplay() {
        let display = CGRect(x: -1920, y: -1080, width: 1920, height: 1080)
        let bar = CGRect(x: -1920, y: -1080, width: 1920, height: 24)
        let menuLevel = Int(CGWindowLevelForKey(.mainMenuWindow))
        func window(_ bounds: CGRect, level: Int, alpha: Double = 1) -> [String: Any] {
            [kCGWindowBounds as String: bounds.dictionaryRepresentation,
             kCGWindowLayer as String: level, kCGWindowAlpha as String: alpha]
        }
        let unrelated = [
            window(bar.offsetBy(dx: 1920, dy: 1080), level: menuLevel),
            window(bar.offsetBy(dx: 0, dy: -24), level: menuLevel),
            window(bar, level: menuLevel, alpha: 0),
            window(bar, level: Int(CGWindowLevelForKey(.statusWindow))),
            window(CGRect(x: -1920, y: -1080, width: 300, height: 24), level: menuLevel)
        ]
        #expect(OSDFullScreenPlacement.menuBarHeight(in: display, windows: unrelated) == 0)
        #expect(OSDFullScreenPlacement.menuBarHeight(in: display,
            windows: unrelated + [window(bar, level: menuLevel)]) == 24)
        #expect(OSDFullScreenPlacement.menuBarHeight(in: display,
            windows: [window(bar.offsetBy(dx: 0, dy: -12), level: menuLevel)]) == 12)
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
            let pointerBefore = NSEvent.mouseLocation
            osd.show(value: 0.5, on: screen)
            osd.setHovered(true)
            #expect(!osd.presentation.isHovered, "pointer before show: \(pointerBefore), after: \(NSEvent.mouseLocation)")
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
}
