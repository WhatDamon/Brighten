import Foundation
import Testing
@testable import BrightenUI

@MainActor
struct OSDAppearancePreferencesTests {
    @Test func aSavedSelectionIsRestoredAndInvalidValuesFallBackToSystem() throws {
        let suite = "org.damon233.brighten.osd-tests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let first = OSDAppearancePreferences(defaults: defaults)
        #expect(first.appearance == .system)
        first.appearance = .traditional
        #expect(OSDAppearancePreferences(defaults: defaults).appearance == .traditional)
        first.appearance = .traditionalGlass
        #expect(OSDAppearancePreferences(defaults: defaults).appearance == .traditionalGlass)
        first.appearance = .legacy
        #expect(OSDAppearancePreferences(defaults: defaults).appearance == .legacy)
        defaults.set("unavailable-style", forKey: OSDAppearancePreferences.key)
        #expect(OSDAppearancePreferences(defaults: defaults).appearance == .system)
    }
}
