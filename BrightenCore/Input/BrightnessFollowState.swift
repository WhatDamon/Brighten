public struct BrightnessFollowState: Sendable {
    private var offset: Double?
    private var lastAppliedBuiltin: Double?

    public init() {}

    public mutating func rebase(builtin: Double, external: Double) {
        guard builtin.isFinite, external.isFinite else { return }
        offset = external - builtin
        lastAppliedBuiltin = builtin
    }

    public mutating func target(builtin: Double, external: Double, maximum: Double, canApply: Bool) -> Double? {
        guard builtin.isFinite, external.isFinite, maximum.isFinite, maximum > 0 else { return nil }
        guard let offset, let baseline = lastAppliedBuiltin else {
            rebase(builtin: builtin, external: external)
            return nil
        }
        guard canApply, abs(builtin - baseline) >= 0.02 else { return nil }
        lastAppliedBuiltin = builtin
        return min(maximum, max(0, builtin + offset))
    }
}
