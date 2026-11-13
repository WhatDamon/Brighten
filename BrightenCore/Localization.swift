import Foundation

public enum L10n {
    private final class ResourceAnchor {}
    public static let bundle = Bundle(for: ResourceAnchor.self)

    public static func text(_ key: String, _ arguments: CVarArg...) -> String {
        let format = bundle.localizedString(forKey: key, value: key, table: nil)
        return arguments.isEmpty ? format : String(format: format, locale: Locale.current, arguments: arguments)
    }
}
