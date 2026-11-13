import Foundation
import Testing
@testable import BrightenCore

struct LocalizationTests {
    @Test func localizedResourcesLoadFromTheFrameworkInBothSupportedLanguages() throws {
        let english = try localizedBundle("en-US")
        let chinese = try localizedBundle("zh-Hans")
        #expect(english.localizedString(forKey: "General", value: nil, table: nil) == "General")
        #expect(chinese.localizedString(forKey: "General", value: nil, table: nil) == "通用")
        #expect(chinese.localizedString(forKey: "Quit", value: nil, table: nil) == "退出")
    }

    @Test func localizedFormatsPreserveVersionAndHardwareErrorArguments() throws {
        for language in ["en-US", "zh-Hans"] {
            let bundle = try localizedBundle(language)
            let version = bundle.localizedString(forKey: "Version %@ (%@)", value: nil, table: nil)
            #expect(String(format: version, "2.3.4", "97").contains("2.3.4 (97)"))
            let failure = bundle.localizedString(
                forKey: "Brightness verification failed: requested %u, actual %u.", value: nil, table: nil)
            let message = String(format: failure, UInt32(63), UInt32(61))
            #expect(message.contains("63"))
            #expect(message.contains("61"))
            #expect(!message.contains("%u"))
        }
    }

    @Test func anUnsupportedLanguageFallsBackToAmericanEnglish() throws {
        let preferred = Bundle.preferredLocalizations(from: L10n.bundle.localizations, forPreferences: ["fr-FR"])
        let language = try #require(preferred.first)
        #expect(language == "en-US")
        let value = try localizedBundle(language).localizedString(forKey: "Automatic brightness", value: nil, table: nil)
        #expect(value == "Automatic brightness")
    }

    private func localizedBundle(_ language: String) throws -> Bundle {
        let path = try #require(L10n.bundle.path(forResource: language, ofType: "lproj"))
        return try #require(Bundle(path: path))
    }
}
