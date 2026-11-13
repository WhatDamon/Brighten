import Foundation

public enum OSDAppearance: String, CaseIterable, Sendable {
    case system
    case tahoe
    case traditional
    case traditionalGlass
    case legacy

    public var requiresLiquidGlass: Bool {
        switch self {
        case .system, .tahoe, .traditionalGlass: true
        case .traditional, .legacy: false
        }
    }
}

/// OSDUIHelper's classic window timeline, recovered from the system binary.
/// See docs/native-osd-glass.md for addresses and runtime observations.
public struct TraditionalOSDTimeline: Sendable {
    public static let fadeDuration: TimeInterval = 0.7
    public static let updateInterval: TimeInterval = 0.01
    public let fadeStartsAt: Date
    public let endsAt: Date

    public static func holdDuration(modifierFlags: UInt = 0) -> TimeInterval {
        modifierFlags & 0xffff0000 == 0x20000 ? 10 : 1
    }

    public init(presentedAt: Date, modifierFlags: UInt = 0) {
        let hold = Self.holdDuration(modifierFlags: modifierFlags)
        fadeStartsAt = presentedAt.addingTimeInterval(hold)
        endsAt = fadeStartsAt.addingTimeInterval(Self.fadeDuration)
    }

    public func alpha(at date: Date) -> Double {
        guard date < endsAt else { return 0 }
        return min(1, max(0, 1 - date.timeIntervalSince(fadeStartsAt) / Self.fadeDuration))
    }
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
