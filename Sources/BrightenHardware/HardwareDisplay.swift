import BrightenCore
import Foundation

public enum HardwareBackend: String, Sendable {
    case ddc = "DDC/CI"
    case apple = "macOS"
    case unavailable = "不可用"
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
        case .unavailable: "这块显示器没有可用的亮度控制通道。"
        case .disconnected: "显示器已断开连接。"
        case .displayChanged: "显示器连接已变化，请重新读取亮度。"
        }
    }
}
