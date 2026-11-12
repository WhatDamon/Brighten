/// An immutable snapshot of the actual per-display RGB calibration tables.
public struct DisplayTransferTable: Equatable, Sendable {
    public enum Error: Swift.Error, Equatable {
        case invalidSampleCount
        case nonfiniteValue
        case invalidFactor
    }

    public let red: [Float]
    public let green: [Float]
    public let blue: [Float]
    public var sampleCount: Int { red.count }

    public init(red: [Float], green: [Float], blue: [Float]) throws {
        guard !red.isEmpty, red.count == green.count, red.count == blue.count,
              red.count <= Int(UInt32.max) else { throw Error.invalidSampleCount }
        guard red.allSatisfy(\.isFinite), green.allSatisfy(\.isFinite), blue.allSatisfy(\.isFinite)
        else { throw Error.nonfiniteValue }
        self.red = red
        self.green = green
        self.blue = blue
    }

    /// Scale the saved profile, never a previously scaled table. Values above one
    /// are intentional for HDR gamma paths; the display owns its output range.
    public func scaled(by factor: Double) throws -> Self {
        guard factor.isFinite, factor >= 0 else { throw Error.invalidFactor }
        if factor == 1 { return self }
        return try Self(
            red: red.map { Float(Double($0) * factor) },
            green: green.map { Float(Double($0) * factor) },
            blue: blue.map { Float(Double($0) * factor) }
        )
    }

    /// The known output of an SDR-only gamma implementation clipping an HDR
    /// write. Preserve the original table so that this readback can be undone.
    public func clampedToSDR() -> Self {
        // The source table is already finite with equal nonempty channels.
        try! Self(red: red.map { min(1, max(0, $0)) },
                  green: green.map { min(1, max(0, $0)) },
                  blue: blue.map { min(1, max(0, $0)) })
    }

    /// CoreGraphics may round table samples on readback. This small absolute
    /// tolerance allows that rounding without accepting a different profile.
    public func isApproximatelyEqual(to other: Self, tolerance: Float = 0.0001) -> Bool {
        guard tolerance.isFinite, tolerance >= 0, sampleCount == other.sampleCount else { return false }
        return zip(red, other.red).allSatisfy { abs($0 - $1) <= tolerance }
            && zip(green, other.green).allSatisfy { abs($0 - $1) <= tolerance }
            && zip(blue, other.blue).allSatisfy { abs($0 - $1) <= tolerance }
    }
}
