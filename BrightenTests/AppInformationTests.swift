import Foundation
import Testing
@testable import BrightenUI

struct AppInformationTests {
    @Test func aboutInformationUsesTheApplicationBundleInsteadOfHardcodedVersionStrings() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".bundle")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: url) }
        let metadata: [String: String] = [
            "CFBundleName": "Brighten Preview",
            "CFBundleShortVersionString": "2.3.4",
            "CFBundleVersion": "97",
            "CFBundleIdentifier": "org.example.brighten-preview"
        ]
        try PropertyListSerialization.data(fromPropertyList: metadata, format: .xml, options: 0)
            .write(to: url.appendingPathComponent("Info.plist"))
        let information = AppInformation(bundle: try #require(Bundle(url: url)))
        #expect(information.name == "Brighten Preview")
        #expect(information.version == "2.3.4")
        #expect(information.build == "97")
        #expect(information.bundleIdentifier == "org.example.brighten-preview")
    }
}
