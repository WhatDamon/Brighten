import Foundation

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
