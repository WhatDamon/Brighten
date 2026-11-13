import Foundation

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
