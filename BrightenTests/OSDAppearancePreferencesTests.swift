import BrightenCore
import Foundation
import Testing
@testable import BrightenUI

@MainActor
struct OSDAppearancePreferencesTests {
    @Test func aSavedSelectionIsRestoredAndInvalidValuesFallBackToSystem() throws {
        let suite = "org.damon233.brighten.osd-tests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let first = OSDAppearancePreferences(defaults: defaults, supportsLiquidGlass: true)
        #expect(first.appearance == .system)
        first.appearance = .traditional
        #expect(OSDAppearancePreferences(defaults: defaults, supportsLiquidGlass: true).appearance == .traditional)
        first.appearance = .traditionalGlass
        #expect(OSDAppearancePreferences(defaults: defaults, supportsLiquidGlass: true).appearance == .traditionalGlass)
        first.appearance = .legacy
        #expect(OSDAppearancePreferences(defaults: defaults, supportsLiquidGlass: true).appearance == .legacy)
        first.appearance = .tahoe
        #expect(OSDAppearancePreferences(defaults: defaults, supportsLiquidGlass: true).appearance == .tahoe)
        defaults.set("unavailable-style", forKey: OSDAppearancePreferences.key)
        #expect(OSDAppearancePreferences(defaults: defaults, supportsLiquidGlass: true).appearance == .system)
    }

    @Test func olderSystemsDefaultToClassicAndPreserveTheSavedGlassPreference() throws {
        let suite = "org.damon233.brighten.osd-compatibility.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(OSDAppearancePreferences(defaults: defaults, supportsLiquidGlass: false).appearance == .traditional)
        for style in ["system", "tahoe", "traditionalGlass"] {
            defaults.set(style, forKey: OSDAppearancePreferences.key)
            let older = OSDAppearancePreferences(defaults: defaults, supportsLiquidGlass: false)
            #expect(older.appearance == .traditional)
            #expect(defaults.string(forKey: OSDAppearancePreferences.key) == style)
            #expect(OSDAppearancePreferences(defaults: defaults, supportsLiquidGlass: true).appearance.rawValue == style)
        }
    }

    @Test func unavailableSelectionsAreRejectedAndLegacyCanStillBeSaved() throws {
        let suite = "org.damon233.brighten.osd-compatibility.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = OSDAppearancePreferences(defaults: defaults, supportsLiquidGlass: false)
        preferences.appearance = .legacy
        for style in [BrightenCore.OSDAppearance.system, .tahoe, .traditionalGlass] {
            preferences.appearance = style
            #expect(preferences.appearance == .legacy)
            #expect(defaults.string(forKey: OSDAppearancePreferences.key) == "legacy")
            #expect(!preferences.isAvailable(style))
        }
        #expect(preferences.isAvailable(.traditional))
        #expect(preferences.isAvailable(.legacy))
    }
}
