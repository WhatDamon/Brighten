/// A value-only brightness-key fixture, independent of AppKit and event-tap ownership.
/// Media key decoding and fine-step policy are informed by Crisp and MonitorControl.
/// See LICENSE-THIRD-PARTY.
public struct BrightnessKeyEvent: Sendable {
    public enum Source: Sendable, Hashable {
        case systemDefined
        case rawMedia
        case function
    }

    public enum Phase: Sendable, Hashable {
        case down
        case up
    }

    public struct Modifiers: OptionSet, Sendable {
        public let rawValue: UInt8
        public init(rawValue: UInt8) { self.rawValue = rawValue }
        public static let shift = Self(rawValue: 1 << 0)
        public static let option = Self(rawValue: 1 << 1)
        public static let command = Self(rawValue: 1 << 2)
        public static let control = Self(rawValue: 1 << 3)
    }

    public let direction: BrightnessDirection
    public let phase: Phase
    public let source: Source
    public let keyCode: UInt16
    public let isRepeat: Bool
    /// The original CGEvent timestamp, in nanoseconds. Zero means unavailable.
    public let timestamp: UInt64
    public let modifiers: Modifiers

    public var isFine: Bool { modifiers.contains([.option, .shift]) }
    public var allowsHandling: Bool {
        !modifiers.contains(.command) && !modifiers.contains(.control)
            && (!modifiers.contains(.option) || modifiers.contains(.shift))
    }

    public static func decode(
        rawType: UInt32,
        keyCode: Int64 = 0,
        subtype: Int16 = 0,
        data1: Int64 = 0,
        modifiers: Modifiers = [],
        isRepeat: Bool = false,
        timestamp: UInt64 = 0
    ) -> Self? {
        let direction: BrightnessDirection
        let phase: Phase
        let source: Source
        let code: UInt16
        let repeating: Bool
        if rawType == 14 {
            guard subtype == 8 else { return nil }
            code = UInt16(truncatingIfNeeded: data1 >> 16)
            switch code {
            case 2: direction = .up
            case 3: direction = .down
            default: return nil
            }
            switch (data1 >> 8) & 0xff {
            case 0x0a: phase = .down
            case 0x0b: phase = .up
            default: return nil
            }
            source = .systemDefined
            repeating = phase == .down && (data1 & 1) != 0
        } else {
            guard rawType == 10 || rawType == 11 else { return nil }
            switch keyCode {
            case 120, 113: direction = .up; source = .function
            case 122, 107: direction = .down; source = .function
            case 144: direction = .up; source = .rawMedia
            case 145: direction = .down; source = .rawMedia
            default: return nil
            }
            code = UInt16(keyCode)
            phase = rawType == 10 ? .down : .up
            repeating = phase == .down && isRepeat
        }
        return Self(direction: direction, phase: phase, source: source, keyCode: code,
                    isRepeat: repeating, timestamp: timestamp, modifiers: modifiers)
    }
}
