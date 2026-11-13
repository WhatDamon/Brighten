import Foundation
import Testing
@testable import BrightenCore

struct BrightnessPreferencesStoreTests {
    @Test func settingsFollowPhysicalUUIDsAndMissingIdentityIsNeverPersisted() throws {
        let suite = "org.damon233.brighten.tests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = BrightnessPreferencesStore(defaults: defaults)
        var profile = BrightnessPreferences()
        profile.curve = 1.5
        profile.softwareDimming = .gamma
        try store.save(profile, uuid: "physical-a")
        #expect(store.load(uuid: "physical-a") == profile)
        #expect(store.load(uuid: "physical-b") == BrightnessPreferences())
        try store.save(profile, uuid: nil)
        #expect(store.load(uuid: nil) == BrightnessPreferences())
    }

    @Test func invalidOrCorruptPreferencesFallBackToSafeDefaults() throws {
        let suite = "org.damon233.brighten.tests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = BrightnessPreferencesStore(defaults: defaults)
        var profile = BrightnessPreferences()
        profile.curve = .nan
        try store.save(profile, uuid: "physical-a")
        #expect(store.load(uuid: "physical-a").curve == 1)
        defaults.set(Data("broken".utf8), forKey: "brightness.preferences.physical-a")
        #expect(store.load(uuid: "physical-a") == BrightnessPreferences())
    }

    /// A payload written by an older build lacks keys that exist today. Decoding must
    /// keep the values it can read instead of resetting the whole profile, otherwise
    /// adding a field silently discards every saved preference.
    @Test func payloadMissingAKeyKeepsTheValuesItStillHas() throws {
        let suite = "org.damon233.brighten.tests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = BrightnessPreferencesStore(defaults: defaults)
        defaults.set(Data(#"{"curve":1.7,"softwareDimming":"gamma"}"#.utf8),
                     forKey: "brightness.preferences.physical-a")
        let loaded = store.load(uuid: "physical-a")
        #expect(loaded.curve == 1.7)
        #expect(loaded.softwareDimming == .gamma)
        #expect(loaded.smoothTransitions == BrightnessPreferences().smoothTransitions)
    }

    /// An unrecognized enum case (written by a newer build that is later downgraded)
    /// must fall back for that field alone rather than discarding the profile.
    @Test func unrecognizedDimmingValueFallsBackForThatFieldOnly() throws {
        let suite = "org.damon233.brighten.tests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = BrightnessPreferencesStore(defaults: defaults)
        defaults.set(Data(#"{"curve":1.4,"smoothTransitions":false,"softwareDimming":"future"}"#.utf8),
                     forKey: "brightness.preferences.physical-a")
        let loaded = store.load(uuid: "physical-a")
        #expect(loaded.curve == 1.4)
        #expect(loaded.smoothTransitions == false)
        #expect(loaded.softwareDimming == BrightnessPreferences().softwareDimming)
    }

    /// A field added in a later version must be ignored by an older build instead of
    /// failing the payload.
    @Test func unknownKeysAreIgnored() throws {
        let suite = "org.damon233.brighten.tests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = BrightnessPreferencesStore(defaults: defaults)
        defaults.set(Data(#"{"curve":1.2,"smoothTransitions":false,"softwareDimming":"gamma","futureField":9}"#.utf8),
                     forKey: "brightness.preferences.physical-a")
        let loaded = store.load(uuid: "physical-a")
        #expect(loaded.curve == 1.2)
        #expect(loaded.smoothTransitions == false)
        #expect(loaded.softwareDimming == .gamma)
    }
}
