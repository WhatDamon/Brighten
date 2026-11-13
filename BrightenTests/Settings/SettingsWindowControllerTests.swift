import AppKit
import SwiftUI
import Testing
@testable import BrightenUI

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
