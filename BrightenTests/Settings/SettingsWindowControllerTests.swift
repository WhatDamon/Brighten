import AppKit
import SwiftUI
import Testing
@testable import BrightenUI

@MainActor
struct SettingsWindowControllerTests {
    @Test func toolbarNavigationSelectsThePageAndSurvivesReopening() throws {
        _ = NSApplication.shared
        let navigation = SettingsNavigation()
        let settings = SettingsWindowController(navigation: navigation) {
            Text(navigation.selection.rawValue).frame(width: 600, height: 480)
        }
        settings.show()
        defer { settings.close() }
        let window = try #require(settings.window)
        let toolbar = try #require(window.toolbar)
        let items = toolbar.items.filter { $0.itemIdentifier != .flexibleSpace }
        #expect(items.map(\.itemIdentifier.rawValue) == ["general", "displays", "about"])
        #expect(toolbar.selectedItemIdentifier?.rawValue == "general")
        #expect(items.allSatisfy { $0.image != nil && !$0.label.isEmpty })
        let displays = try #require(items.first { $0.itemIdentifier.rawValue == "displays" })
        let action = try #require(displays.action)
        #expect(NSApp.sendAction(action, to: displays.target, from: displays))
        #expect(navigation.selection == .displays)
        #expect(toolbar.selectedItemIdentifier?.rawValue == "displays")
        #expect(window.title == SettingsPage.displays.title)
        window.close()
        settings.show()
        #expect(settings.window === window)
        #expect(navigation.selection == .displays)
        #expect(window.toolbar === toolbar)
    }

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
