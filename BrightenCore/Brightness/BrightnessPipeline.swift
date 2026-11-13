import Foundation

/// The direction of a brightness key press or step request.
public enum BrightnessDirection: Sendable {
    case up
    case down
}

public struct BrightnessOutput: Equatable, Sendable {
    public let hardwareLevel: Double?
    public let gammaFactor: Double?
    public let shadeOpacity: Double?
    public let edrFactor: Double?
}

/// A logical slider can use a hardware channel and exactly one software layer.
/// The low-range blend and HDR mappings follow Crisp; see LICENSE-THIRD-PARTY.
public enum BrightnessPipeline {
    public static func logicalLevel(hardware: Double, preferences: BrightnessPreferences) -> Double {
        guard hardware.isFinite else { return 0 }
        return pow(min(1, max(0, hardware)), 1 / preferences.curveExponent)
    }

    public static func output(
        level: Double, preferences: BrightnessPreferences, hardwareAvailable: Bool,
        nativeDisplay: Bool, hdrBoostEnabled: Bool = false, headroom: Double = 1,
        externalHDRActive: Bool = false
    ) -> BrightnessOutput? {
        guard level.isFinite else { return nil }
        let logical = min(hdrBoostEnabled ? 2 : 1, max(0, level))
        let sdr = min(1, logical)
        let hardware = pow(sdr, preferences.curveExponent)
        if (hdrBoostEnabled || externalHDRActive), !nativeDisplay {
            let factor = logical > 1 ? pow(4, (logical - 1) / 2.2) : max(0.05, hardware)
            return BrightnessOutput(hardwareLevel: nil, gammaFactor: factor == 1 ? nil : factor,
                                    shadeOpacity: nil, edrFactor: nil)
        }
        guard hardwareAvailable || preferences.softwareDimming != .disabled else { return nil }
        var factor = 1.0
        if !hardwareAvailable { factor = max(0.05, hardware) }
        else if !nativeDisplay, preferences.softwareDimming != .disabled, sdr < 0.15 {
            factor = max(0.05, sdr / 0.15)
        }
        let edr: Double?
        if hdrBoostEnabled, nativeDisplay, logical > 1 {
            let available = headroom.isFinite ? max(1, headroom) : 1
            edr = available > 1.05 ? pow(available, logical - 1) : 1.12
        } else { edr = hdrBoostEnabled && nativeDisplay ? 1 : nil }
        return BrightnessOutput(
            hardwareLevel: hardwareAvailable ? hardware : nil,
            gammaFactor: preferences.softwareDimming == .gamma && factor != 1 ? factor : nil,
            shadeOpacity: preferences.softwareDimming == .shade && factor != 1 ? 1 - factor : nil,
            edrFactor: edr
        )
    }

    public static func next(
        from current: Double, direction: BrightnessDirection, fine: Bool = false,
        hardwareMaximum: UInt16, preferences: BrightnessPreferences, hardwareAvailable: Bool,
        nativeDisplay: Bool, hdrBoostEnabled: Bool = false, headroom: Double = 1,
        externalHDRActive: Bool = false
    ) -> Double? {
        guard hardwareMaximum > 0, current.isFinite else { return nil }
        let stops = fine ? 64 : 16
        let ceiling = hdrBoostEnabled ? 2 : 1
        func mapped(_ level: Double) -> BrightnessOutput? {
            output(level: level, preferences: preferences, hardwareAvailable: hardwareAvailable,
                   nativeDisplay: nativeDisplay, hdrBoostEnabled: hdrBoostEnabled, headroom: headroom,
                   externalHDRActive: externalHDRActive)
        }
        guard let original = mapped(current) else { return nil }
        func equivalent(_ candidate: BrightnessOutput) -> Bool {
            func raw(_ level: Double?) -> UInt16? {
                level.map { UInt16(($0 * Double(hardwareMaximum)).rounded()) }
            }
            return raw(candidate.hardwareLevel) == raw(original.hardwareLevel)
                && candidate.gammaFactor == original.gammaFactor
                && candidate.shadeOpacity == original.shadeOpacity
                && candidate.edrFactor == original.edrFactor
        }
        let values = direction == .up
            ? Array(1...(stops * ceiling))
            : Array(stride(from: stops * ceiling - 1, through: 0, by: -1))
        for stop in values {
            let level = Double(stop) / Double(stops)
            guard direction == .up ? level > current : level < current,
                  let candidate = mapped(level), !equivalent(candidate) else { continue }
            return level
        }
        return direction == .up ? Double(ceiling) + 1 / Double(stops) : 0
    }
}
