import Foundation

struct AppInformation {
    let name: String
    let version: String
    let build: String
    let bundleIdentifier: String

    init(bundle: Bundle = .main) {
        name = bundle.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "Brighten"
        version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
        build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"
        bundleIdentifier = bundle.bundleIdentifier ?? "org.damon233.brighten"
    }
}
