import AppKit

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
