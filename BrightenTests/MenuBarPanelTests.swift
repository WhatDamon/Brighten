import AppKit
import SwiftUI
import Testing
@testable import BrightenUI

@MainActor
struct MenuBarPanelTests {
    @Test func menuBuildsItsContentOnlyOnFirstOpenAndReusesIt() throws {
        _ = NSApplication.shared
        var creations = 0
        let menu = MenuBarController(presentation: MenuBarPopoverState(), synchronize: {}) {
            creations += 1
            return Color.clear.frame(width: 300, height: 120)
        }
        defer { menu.stop() }
        #expect(creations == 0)
        menu.close()
        #expect(creations == 0)
        let anchor = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        defer { NSStatusBar.system.removeStatusItem(anchor) }
        let button = try #require(anchor.button)
        #expect(NSApp.sendAction(NSSelectorFromString("togglePanel:"), to: menu, from: button))
        #expect(creations == 1)
        menu.close()
        #expect(NSApp.sendAction(NSSelectorFromString("togglePanel:"), to: menu, from: button))
        #expect(creations == 1)
    }

    @Test func glassAndControlsFillTheSameBoundsWhileTheMenuGrowsAndShrinks() throws {
        guard #available(macOS 26.0, *) else { return }
        _ = NSApplication.shared
        let hosting = NSHostingController(rootView: Color.clear)
        let panel = MenuBarPanel(contentController: hosting)
        defer { panel.close() }
        let glass = try #require(panel.contentView as? NSGlassEffectView)

        for size in [NSSize(width: 300, height: 123), NSSize(width: 300, height: 360),
                     NSSize(width: 260, height: 123)] {
            panel.setFrame(NSRect(origin: NSPoint(x: 100, y: 100), size: size), display: false)
            glass.layoutSubtreeIfNeeded()
            #expect(glass.bounds.size == size)
            #expect(hosting.view.frame == glass.bounds)
            #expect(glass.contentView === hosting.view)
        }
    }

    @Test func olderSystemMaterialAndControlsResizeTogether() throws {
        _ = NSApplication.shared
        let hosting = NSHostingController(rootView: Color.clear)
        let panel = MenuBarPanel(contentController: hosting, usesLiquidGlass: false)
        defer { panel.close() }
        let material = try #require(panel.contentView as? NSVisualEffectView)
        #expect(material.material == .popover)
        #expect(hosting.view.superview === material)
        for size in [NSSize(width: 300, height: 123), NSSize(width: 300, height: 360),
                     NSSize(width: 260, height: 123)] {
            panel.setFrame(NSRect(origin: .zero, size: size), display: false)
            material.layoutSubtreeIfNeeded()
            #expect(material.bounds.size == size)
            #expect(hosting.view.frame == material.bounds)
        }
    }
}

@MainActor
struct SettingsWindowControllerTests {
    @Test func settingsAreCreatedLazilyAndReopenInTheSameWindow() throws {
        _ = NSApplication.shared
        var creations = 0
        let settings = SettingsWindowController {
            creations += 1
            return Color.clear.frame(width: 600, height: 480)
        }
        #expect(settings.window == nil)
        #expect(creations == 0)
        settings.show()
        let first = try #require(settings.window)
        defer { settings.close() }
        #expect(creations == 1)
        #expect(first.isVisible)
        #expect(first.contentView?.bounds.size == NSSize(width: 600, height: 480))
        first.close()
        settings.show()
        #expect(settings.window === first)
        #expect(first.isVisible)
        #expect(creations == 1)
    }
}
