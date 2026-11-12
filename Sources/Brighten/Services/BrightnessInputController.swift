import AppKit
import Foundation
import Observation

/// App lifetime ownership for keyboard input and the optional native auto source.
@MainActor
@Observable
final class BrightnessInputController {
    let keys: BrightnessKeyService
    let automatic: AutoBrightnessService

    init(brightness: BrightnessController, displays: DisplayCatalog, defaults: UserDefaults = .standard,
         source: any AutoBrightnessMonitoring = NativeBrightnessSource(),
         keyboardDependencies: BrightnessKeyDependencies = .live,
         pointer: (@MainActor () -> UInt32?)? = nil, automaticallyPoll: Bool = true) {
        let automatic = AutoBrightnessService(
            defaults: defaults, source: source,
            displays: { [weak brightness] in brightness?.automaticBrightnessDisplays ?? [] },
            apply: { [weak brightness] id, level in brightness?.setBrightness(level, for: id, isAutomatic: true) },
            nativeRead: { [weak brightness] id, level in brightness?.adoptNativeBrightness(level, for: id) },
            automaticallyPoll: automaticallyPoll
        )
        self.automatic = automatic
        let pointer = pointer ?? { [weak displays] in displays?.displayUnderPointer }
        keys = BrightnessKeyService(
            target: { [weak brightness] in
                guard let id = pointer() else { return nil }
                return brightness?.keyboardTarget(for: id)
            },
            step: { [weak brightness] target, direction, fine in brightness?.step(direction, fine: fine, target: target) },
            nativeKeyActivity: { [weak automatic] in automatic?.nativeKeyActivity($0) },
            defaults: defaults, dependencies: keyboardDependencies
        )
        brightness.onTopologyChanging = { [weak automatic] in automatic?.suspend() }
        brightness.onTopologyChanged = { [weak automatic] in automatic?.reconcile() }
        brightness.onManualAdjustment = { [weak automatic] in automatic?.manualAdjustment(displayID: $0) }
    }

    func start() { keys.start(); automatic.reconcile() }
    func stop() { keys.stop(); automatic.stop() }
}
