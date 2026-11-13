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

    public init() {}

    public var curveExponent: Double { curve.isFinite ? min(2, max(0.5, curve)) : 1 }

    // Synthesized decoding would fail the whole payload whenever a stored value
    // predates a field, and the store silently falls back to defaults, so any
    // schema addition would wipe every saved preference. Decode key by key and
    // keep the declared default for anything missing or unrecognized.
    private enum CodingKeys: String, CodingKey {
        case curve
        case smoothTransitions
        case softwareDimming
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = BrightnessPreferences()
        curve = try container.decodeIfPresent(Double.self, forKey: .curve) ?? defaults.curve
        smoothTransitions = try container.decodeIfPresent(Bool.self, forKey: .smoothTransitions)
            ?? defaults.smoothTransitions
        softwareDimming = (try? container.decodeIfPresent(SoftwareDimming.self, forKey: .softwareDimming))
            .flatMap { $0 } ?? defaults.softwareDimming
    }
}
