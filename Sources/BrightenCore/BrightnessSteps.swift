// Directional 16/64-stop stepping is informed by Crisp's BrightnessKeySteps
// and MonitorControl. This version also skips stops lost to DDC quantization.
// See LICENSE-THIRD-PARTY.
public enum BrightnessDirection: Sendable {
    case up
    case down
}

public enum BrightnessSteps {
    public static func next(
        from current: Double,
        direction: BrightnessDirection,
        fine: Bool = false,
        maximum: UInt16
    ) -> Double? {
        guard let range = try? DDCBrightnessReading(current: 0, maximum: maximum),
              let currentRaw = try? range.rawValue(for: current) else { return nil }
        let stops = fine ? 64 : 16
        switch direction {
        case .up:
            for stop in 1...stops {
                let level = Double(stop) / Double(stops)
                if let raw = try? range.rawValue(for: level), raw > currentRaw { return level }
            }
            // Preserve the extra attempt for the OSD's upper-limit feedback.
            return 1 + 1 / Double(stops)
        case .down:
            for stop in stride(from: stops - 1, through: 0, by: -1) {
                let level = Double(stop) / Double(stops)
                if let raw = try? range.rawValue(for: level), raw < currentRaw { return level }
            }
            return 0
        }
    }
}
