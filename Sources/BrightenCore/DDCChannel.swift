public protocol DDCByteTransport {
    func write(_ packet: [UInt8]) throws
    func read() throws -> [UInt8]
}

public struct DDCChannel {
    private let transport: any DDCByteTransport

    public init(transport: any DDCByteTransport) { self.transport = transport }

    public func readBrightness() throws -> DDCBrightnessReading {
        var lastError: any Error = DDCError.invalidReply
        for _ in 0..<4 {
            do {
                try transport.write(DDCPacket.getBrightness)
                return try DDCPacket.decodeBrightness(transport.read())
            } catch DDCError.unsupportedVCP {
                throw DDCError.unsupportedVCP
            } catch {
                lastError = error
            }
        }
        throw lastError
    }

    public func writeBrightness(_ level: Double, maximum: UInt16) throws -> DDCBrightnessReading {
        let range = try DDCBrightnessReading(current: 0, maximum: maximum)
        let requested = try range.rawValue(for: level)
        try transport.write(DDCPacket.setBrightness(requested))
        var actual: UInt16 = 0
        for _ in 0..<3 {
            let reading = try readBrightness()
            actual = reading.current
            if reading.maximum == maximum, actual == requested { return reading }
        }
        throw DDCError.verificationFailed(expected: requested, actual: actual)
    }
}
