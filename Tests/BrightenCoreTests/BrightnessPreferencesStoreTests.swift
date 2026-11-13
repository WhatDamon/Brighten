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
}
