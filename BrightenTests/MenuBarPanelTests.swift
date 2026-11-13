import AppKit
import SwiftUI
import Testing
@testable import BrightenUI

@MainActor
struct MenuBarPanelTests {
    @Test func glassAndControlsFillTheSameBoundsWhileTheMenuGrowsAndShrinks() throws {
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
}
