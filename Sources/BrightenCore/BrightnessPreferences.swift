import Foundation

public enum SoftwareDimming: String, Codable, CaseIterable, Sendable {
    case disabled
    case gamma
    case shade
}

public struct BrightnessPreferences: Codable, Equatable, Sendable {
    public var curve: Double = 1
    public var smoothTransitions = true
    public var softwareDimming: SoftwareDimming = .disabled
    public var followsBuiltin = false

    public init() {}

    public var curveExponent: Double { curve.isFinite ? min(2, max(0.5, curve)) : 1 }
}
