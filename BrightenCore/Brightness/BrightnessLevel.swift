public struct BrightnessLevel: Equatable, Sendable {
    public let value: Double

    public init?(_ value: Double) {
        guard value.isFinite else { return nil }
        self.value = min(1, max(0, value))
    }

    public var symbolName: String {
        value <= 5.0 / 16 ? "sun.min.fill" : "sun.max.fill"
    }
}
