public struct BrightnessUpdate: Sendable {
    public let level: BrightnessLevel
    public let isUpperLimitAttempt: Bool

    public init?(from previous: BrightnessLevel, requested: Double) {
        guard let level = BrightnessLevel(requested) else { return nil }
        self.level = level
        isUpperLimitAttempt = previous.value == 1 && requested > 1
    }
}
