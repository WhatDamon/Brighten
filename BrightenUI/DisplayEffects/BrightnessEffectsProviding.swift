import Foundation

@MainActor
protocol BrightnessEffectsProviding: AnyObject {
    func hdrCapability(for displayID: UInt32, isBuiltin: Bool) -> DisplayHDRCapability
    func enableHDR(for displayID: UInt32, isBuiltin: Bool) async throws
    func disableHDR(for displayID: UInt32) async throws
    func currentHeadroom(for displayID: UInt32) -> Double
    func hdrMode(for displayID: UInt32) -> Bool?
    func apply(displayID: UInt32, gammaFactor: Double?, shadeOpacity: Double?, edrFactor: Double?) throws
    func restore(displayID: UInt32) throws
    func restoreAll() -> [String]
    func restoreAllAndWait() async -> [String]
}

extension DisplayEffectsController: BrightnessEffectsProviding {}

extension BrightnessEffectsProviding {
    func restoreAllAndWait() async -> [String] { restoreAll() }
}
