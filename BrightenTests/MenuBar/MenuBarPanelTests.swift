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

    @Test func olderMaterialMasksTheBackdropOutsideEveryRoundedCorner() throws {
        _ = NSApplication.shared
        let hosting = NSHostingController(rootView: Color.clear)
        let panel = MenuBarPanel(contentController: hosting, usesLiquidGlass: false)
        defer { panel.close() }
        let material = try #require(panel.contentView as? NSVisualEffectView)
        let mask = try #require(material.maskImage)

        // Draw through AppKit's stretchable image path, as the effect view does.
        // A rectangular backing or a mask stretched without cap insets would
        // paint the corner samples or clear the straight edge samples.
        for size in [NSSize(width: 300, height: 123), NSSize(width: 300, height: 360),
                     NSSize(width: 260, height: 123)] {
            let bitmap = try #require(NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height),
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
            mask.draw(in: NSRect(origin: .zero, size: size), from: .zero, operation: .copy, fraction: 1)
            NSGraphicsContext.restoreGraphicsState()
            let width = Int(size.width), height = Int(size.height)
            for (x, y) in [(0, 0), (width - 1, 0), (0, height - 1), (width - 1, height - 1)] {
                #expect(try #require(bitmap.colorAt(x: x, y: y)).alphaComponent < 0.01)
            }
            for (x, y) in [(width / 2, 0), (0, height / 2), (width - 1, height / 2),
                           (width / 2, height - 1), (width / 2, height / 2),
                           (20, 0), (width - 21, 0), (20, height - 1), (width - 21, height - 1),
                           (0, 20), (0, height - 21), (width - 1, 20), (width - 1, height - 21)] {
                #expect(try #require(bitmap.colorAt(x: x, y: y)).alphaComponent > 0.99)
            }
        }
        #expect(material.layer?.masksToBounds == true)
        #expect(!panel.isOpaque)
        #expect(panel.backgroundColor == .clear)
    }
}
