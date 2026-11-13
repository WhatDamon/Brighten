import BrightenCore
import Foundation
import Testing
@testable import BrightenUI

@MainActor
struct OSDAppearancePreferencesTests {
    @Test func defaultsFollowTheOSVersionIncludingThe27Point2Boundary() throws {
        let suite = "org.damon233.brighten.osd-version-defaults.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let cases: [(Int, Int, Int, OSDAppearance)] = [
            (14, 0, 0, .traditional), (14, 7, 1, .traditional), (15, 7, 9, .traditional),
            (26, 0, 0, .tahoe), (26, 9, 9, .tahoe),
            (27, 0, 9, .tahoe), (27, 1, 99, .tahoe),
            (27, 2, 0, .system), (27, 2, 1, .system), (27, 10, 0, .system),
            (28, 0, 0, .system)
        ]
        for (major, minor, patch, expected) in cases {
            let version = OperatingSystemVersion(majorVersion: major, minorVersion: minor, patchVersion: patch)
            let preferences = OSDAppearancePreferences(defaults: defaults, operatingSystemVersion: version)
            #expect(preferences.appearance == expected, "macOS \(major).\(minor).\(patch)")
            #expect(preferences.supportsLiquidGlass == (major >= 26))
            #expect(defaults.object(forKey: OSDAppearancePreferences.key) == nil)
            defaults.set("unknown-style", forKey: OSDAppearancePreferences.key)
            #expect(OSDAppearancePreferences(defaults: defaults, operatingSystemVersion: version).appearance == expected)
            #expect(defaults.string(forKey: OSDAppearancePreferences.key) == "unknown-style")
            defaults.removeObject(forKey: OSDAppearancePreferences.key)
        }
    }

    @Test func anUnchosenDefaultFollowsAnOSUpgradeWhileAManualChoiceSurvives() throws {
        let suite = "org.damon233.brighten.osd-version-upgrade.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let old = OperatingSystemVersion(majorVersion: 27, minorVersion: 1, patchVersion: 0)
        let new = OperatingSystemVersion(majorVersion: 27, minorVersion: 2, patchVersion: 0)
        #expect(OSDAppearancePreferences(defaults: defaults, operatingSystemVersion: old).appearance == .tahoe)
        #expect(OSDAppearancePreferences(defaults: defaults, operatingSystemVersion: new).appearance == .system)
        let preferences = OSDAppearancePreferences(defaults: defaults, operatingSystemVersion: new)
        preferences.appearance = .tahoe
        #expect(OSDAppearancePreferences(defaults: defaults, operatingSystemVersion: new).appearance == .tahoe)
        defaults.set(OSDAppearance.system.rawValue, forKey: OSDAppearancePreferences.key)
        #expect(OSDAppearancePreferences(defaults: defaults, operatingSystemVersion: old).appearance == .system)
    }

    @Test func aSavedSelectionIsRestoredAndInvalidValuesFallBackToSystem() throws {
        let suite = "org.damon233.brighten.osd-tests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let current = OperatingSystemVersion(majorVersion: 27, minorVersion: 2, patchVersion: 0)
        let first = OSDAppearancePreferences(defaults: defaults, supportsLiquidGlass: true, operatingSystemVersion: current)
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
        #expect(OSDAppearancePreferences(defaults: defaults, supportsLiquidGlass: true, operatingSystemVersion: current).appearance == .system)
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
