import BrightenCore
import BrightenHardware

protocol BrightnessHardwareProviding: Sendable {
    func scan() async -> [HardwareDisplay]
    func read(displayID: UInt32) async throws -> DDCBrightnessReading
    func write(displayID: UInt32, level: Double) async throws -> DDCBrightnessReading
}

extension DisplayHardware: BrightnessHardwareProviding {}
