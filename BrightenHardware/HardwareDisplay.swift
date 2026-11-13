import BrightenCore
import Foundation

public enum HardwareBackend: String, Sendable {
    case ddc = "DDC/CI"
    case apple = "macOS"
    case unavailable = "Unavailable"

    public var localizedName: String { self == .unavailable ? L10n.text("Unavailable") : rawValue }
}

public struct HardwareDisplay: Identifiable, Sendable {
    public let id: UInt32
    public let name: String
    public let uuid: String?
    public let isBuiltin: Bool
    public let isActive: Bool
    public let signature: String
    public let backend: HardwareBackend
    public let reading: DDCBrightnessReading?
    public let error: String?

    public var canControl: Bool { backend != .unavailable && reading != nil }

    public init(id: UInt32, name: String, uuid: String?, isBuiltin: Bool, isActive: Bool = true, signature: String,
                backend: HardwareBackend, reading: DDCBrightnessReading?, error: String?) {
        self.id = id
        self.name = name
        self.uuid = uuid
        self.isBuiltin = isBuiltin
        self.isActive = isActive
        self.signature = signature
        self.backend = backend
        self.reading = reading
        self.error = error
    }
}

enum HardwareError: Error, LocalizedError {
    case unavailable
    case disconnected
    case displayChanged

    var errorDescription: String? {
        switch self {
        case .unavailable: L10n.text("No brightness control channel is available for this display.")
        case .disconnected: L10n.text("The display has been disconnected.")
        case .displayChanged: L10n.text("The display connection has changed. Read the brightness again.")
        }
    }
}
