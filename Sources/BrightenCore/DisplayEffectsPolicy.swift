/// Pure readiness and bootstrap policy. Current headroom may remain SDR until
/// a rendering context asks for EDR; potential headroom describes support.
public enum DisplayEffectsPolicy {
    public static func hdrReady(preference: Bool, potential: Double) -> Bool {
        preference && potential.isFinite && potential > 1.05
    }

    /// A short warmup can request a small EDR value before the live current
    /// headroom rises. Established contexts always obey the live ceiling.
    public static func edrFactor(requested: Double, current: Double, potential: Double, warmingUp: Bool) -> Double? {
        guard requested.isFinite, current.isFinite, potential.isFinite,
              requested >= 1, current >= 1, potential > 1.05 else { return nil }
        if requested == 1 { return 1 }
        if current > 1 { return min(requested, current, potential, 16) }
        return warmingUp ? min(requested, potential, 1.12) : nil
    }
}
