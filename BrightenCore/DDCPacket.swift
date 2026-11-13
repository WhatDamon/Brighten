import Foundation

public enum DDCError: Error, Equatable, Sendable, LocalizedError {
    case invalidReply
    case checksumMismatch
    case unexpectedVCP(UInt8)
    case unsupportedVCP
    case invalidRange
    case invalidLevel
    case transportFailure(Int32)
    case verificationFailed(expected: UInt16, actual: UInt16)

    public var errorDescription: String? {
        switch self {
        case .invalidReply, .checksumMismatch, .unexpectedVCP:
            L10n.text("The display returned invalid brightness data. Check its DDC/CI settings and connection.")
        case .unsupportedVCP:
            L10n.text("The display does not support brightness control over DDC/CI.")
        case .invalidRange:
            L10n.text("The display returned an invalid brightness range.")
        case .invalidLevel:
            L10n.text("The brightness value is invalid.")
        case .transportFailure(let status):
            L10n.text("DDC/CI communication failed (%@).", String(UInt32(bitPattern: status), radix: 16))
        case .verificationFailed(let expected, let actual):
            L10n.text("Brightness verification failed: requested %u, actual %u.", UInt32(expected), UInt32(actual))
        }
    }
}

public struct DDCBrightnessReading: Equatable, Sendable {
    public let current: UInt16
    public let maximum: UInt16
    public var normalized: Double { Double(current) / Double(maximum) }

    public init(current: UInt16, maximum: UInt16) throws {
        guard maximum > 0, current <= maximum else { throw DDCError.invalidRange }
        self.current = current
        self.maximum = maximum
    }

    public func rawValue(for level: Double) throws -> UInt16 {
        guard let level = BrightnessLevel(level) else { throw DDCError.invalidLevel }
        return UInt16((level.value * Double(maximum)).rounded())
    }
}

public enum DDCPacket {
    // IOAVService supplies the host data address separately from this payload.
    public static let getBrightness: [UInt8] = [0x82, 0x01, 0x10, 0xfd]

    public static func setBrightness(_ value: UInt16) -> [UInt8] {
        let payload: [UInt8] = [0x84, 0x03, 0x10, UInt8(value >> 8), UInt8(value & 0xff)]
        return payload + [payload.reduce(0x6e ^ 0x51, ^)]
    }

    public static func decodeBrightness(_ reply: [UInt8]) throws -> DDCBrightnessReading {
        guard reply.count == 11, reply[0] == 0x6e, reply[1] == 0x88,
              reply[2] == 0x02 else { throw DDCError.invalidReply }
        guard reply.dropLast().reduce(0x50, ^) == reply[10] else { throw DDCError.checksumMismatch }
        guard reply[4] == 0x10 else { throw DDCError.unexpectedVCP(reply[4]) }
        guard reply[3] == 0 else { throw DDCError.unsupportedVCP }
        guard reply[5] == 0 else { throw DDCError.invalidReply }
        return try DDCBrightnessReading(
            current: UInt16(reply[8]) << 8 | UInt16(reply[9]),
            maximum: UInt16(reply[6]) << 8 | UInt16(reply[7])
        )
    }
}
