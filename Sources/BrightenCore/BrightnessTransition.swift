import Foundation

public enum BrightnessTransition {
    /// Few verified hardware writes instead of an unbounded stream of animation frames.
    public static func samples(from start: Double, to target: Double, maximumSteps: Int = 4) -> [Double] {
        guard start.isFinite, target.isFinite, start != target, maximumSteps > 0 else { return [] }
        let count = min(4, maximumSteps)
        return (1...count).map { step in
            if step == count { return target }
            let t = Double(step) / Double(count)
            return start + (target - start) * (1 - pow(1 - t, 2))
        }
    }
}
