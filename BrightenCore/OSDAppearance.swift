import Foundation

public enum OSDAppearance: String, CaseIterable, Sendable {
    case system
    case traditional
    case traditionalGlass
}

public struct TraditionalOSDRequest: Equatable, Sendable {
    public let displayID: UInt32
    public let filledChiclets: UInt32
    public let totalChiclets: UInt32
    public let millisecondsUntilFade: UInt32

    public init?(displayID: UInt32, value: Double, maximum: Double = 1, millisecondsUntilFade: UInt32 = 1000) {
        guard value.isFinite, maximum.isFinite, maximum > 0 else { return nil }
        self.displayID = displayID
        self.filledChiclets = UInt32((min(1, max(0, value / maximum)) * 10_000).rounded())
        self.totalChiclets = 10_000
        self.millisecondsUntilFade = millisecondsUntilFade
    }
}
