import Foundation

public protocol DDCByteTransport {
    func write(_ packet: [UInt8]) throws
    func read() throws -> [UInt8]
    func write(_ packet: [UInt8], checkCancellation: () throws -> Void) throws
    func read(checkCancellation: () throws -> Void) throws -> [UInt8]
    func waitBeforeRetry()
}

public extension DDCByteTransport {
    func write(_ packet: [UInt8], checkCancellation: () throws -> Void) throws {
        try checkCancellation()
        try write(packet)
    }
    func read(checkCancellation: () throws -> Void) throws -> [UInt8] {
        try checkCancellation()
        return try read()
    }
    func waitBeforeRetry() {}
}

public struct DDCChannel {
    private let transport: any DDCByteTransport
    private let checkCancellation: () throws -> Void

    public init(transport: any DDCByteTransport, checkCancellation: @escaping () throws -> Void = {}) {
        self.transport = transport
        self.checkCancellation = checkCancellation
    }

    public func readBrightness() throws -> DDCBrightnessReading {
        var lastError: any Error = DDCError.invalidReply
        for attempt in 0..<4 {
            try checkCancellation()
            let start = ContinuousClock.now
            do {
                try transport.write(DDCPacket.getBrightness, checkCancellation: checkCancellation)
                try checkCancellation()
                return try DDCPacket.decodeBrightness(transport.read(checkCancellation: checkCancellation))
            } catch DDCError.unsupportedVCP {
                throw DDCError.unsupportedVCP
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                // A driver timeout is unlikely to recover through immediate retries.
                guard start.duration(to: .now) < .seconds(3) else { throw error }
                lastError = error
                if attempt < 3 { transport.waitBeforeRetry() }
            }
        }
        throw lastError
    }

    public func writeBrightness(_ level: Double, maximum: UInt16) throws -> DDCBrightnessReading {
        let range = try DDCBrightnessReading(current: 0, maximum: maximum)
        let requested = try range.rawValue(for: level)
        // Bounded Set retries follow MonitorControl/Crisp. Acknowledgment alone
        // still cannot mark a write successful: exact readback is mandatory.
        for attempt in 0..<3 {
            try checkCancellation()
            let start = ContinuousClock.now
            do {
                try transport.write(DDCPacket.setBrightness(requested), checkCancellation: checkCancellation)
                break
            } catch DDCError.transportFailure(let status) {
                guard attempt < 2, start.duration(to: .now) < .seconds(3) else {
                    throw DDCError.transportFailure(status)
                }
                transport.waitBeforeRetry()
            }
        }
        var actual: UInt16 = 0
        for _ in 0..<3 {
            let reading = try readBrightness()
            actual = reading.current
            if reading.maximum == maximum, actual == requested { return reading }
        }
        throw DDCError.verificationFailed(expected: requested, actual: actual)
    }
}
