import AppKit
import BrightenCore
import BrightenHardware

protocol BrightnessHardwareProviding: Sendable {
    func scan() async -> [HardwareDisplay]
    func read(displayID: UInt32) async throws -> DDCBrightnessReading
    func write(displayID: UInt32, level: Double) async throws -> DDCBrightnessReading
}

extension DisplayHardware: BrightnessHardwareProviding {}

enum BrightnessFeedback: Sendable {
    case osd
    case none
}

@MainActor
protocol BrightnessOSDProviding: AnyObject {
    var displayID: UInt32? { get }
    var isVisible: Bool { get }
    var onLevelChange: (@MainActor (UInt32, Double) -> Void)? { get set }
    func show(value: Double, for displayID: UInt32, previousValue: Double?, maximum: Double)
    func update(value: Double)
    func hide()
}

extension OSDController: BrightnessOSDProviding {
    var isVisible: Bool { presentation.isVisible }

    func show(value: Double, for displayID: UInt32, previousValue: Double?, maximum: Double) {
        guard let screen = NSScreen.screens.first(where: { $0.displayID == displayID }) else { return }
        show(value: value, on: screen, previousValue: previousValue, maximum: maximum)
    }
}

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
