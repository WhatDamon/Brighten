import AppKit
import BrightenCore
import CoreGraphics
import Darwin

struct DisplayHDRCapability {
    let canBoost: Bool
    let requiresModeSwitch: Bool
    let reason: String?
}

/// MonitorPanel is optional and private. The exact MPDisplayMgr.init(), displays,
/// displayID, hasHDRModes, preferHDRModes and setPreferHDRModes: contract is from
/// Crisp's MIT BrightnessBoostService.swift (d16e970c762437ba0dbfd4f13bbed80b0e5ae893).
@MainActor
final class HDRModeBridge {
    private struct Change {
        let uuid: String
        let original: Bool
        let token: UUID
    }

    private let displayProvider: @MainActor (UInt32) -> NSObject?
    private let uuidProvider: @MainActor (UInt32) -> String?
    private let potentialProvider: @MainActor (UInt32) -> Double?
    private let builtinProvider: @MainActor (UInt32) -> Bool
    private var changes: [UInt32: Change] = [:]
    private var requests: [UInt32: UUID] = [:]

    convenience init() {
        let managerType: NSObject.Type?
        if dlopen("/System/Library/PrivateFrameworks/MonitorPanel.framework/MonitorPanel", RTLD_LAZY) != nil {
            managerType = NSClassFromString("MPDisplayMgr") as? NSObject.Type
        } else {
            managerType = nil
        }
        self.init(displayProvider: { id in
            // MPDisplayMgr and MPDisplay may retain preference snapshots. Use a
            // fresh manager for every observation rather than our last setter's
            // cached object as evidence of a successful system mode change.
            guard let manager = managerType?.init(), manager.responds(to: NSSelectorFromString("displays")),
                  let displays = manager.value(forKey: "displays") as? [NSObject] else { return nil }
            return displays.first { display in
                display.responds(to: NSSelectorFromString("displayID"))
                    && (display.value(forKey: "displayID") as? NSNumber)?.uint32Value == id
            }
        }, uuidProvider: { DisplayEffectsIdentity.uuid(for: $0) }, potentialProvider: { id in
            DisplayEffectsIdentity.screen(for: id).map { Double($0.maximumPotentialExtendedDynamicRangeColorComponentValue) }
        }, builtinProvider: { CGDisplayIsBuiltin($0) != 0 })
    }

    /// Injectable read/set boundary for regression tests without display APIs.
    init(displayProvider: @escaping @MainActor (UInt32) -> NSObject?,
         uuidProvider: @escaping @MainActor (UInt32) -> String?,
         potentialProvider: @escaping @MainActor (UInt32) -> Double?,
         builtinProvider: @escaping @MainActor (UInt32) -> Bool) {
        self.displayProvider = displayProvider
        self.uuidProvider = uuidProvider
        self.potentialProvider = potentialProvider
        self.builtinProvider = builtinProvider
    }

    func capability(for id: UInt32, isBuiltin: Bool) -> DisplayHDRCapability {
        guard uuidProvider(id) != nil, let potential = potentialProvider(id) else {
            return .init(canBoost: false, requiresModeSwitch: false, reason: L10n.text("The display is no longer available."))
        }
        if isBuiltin {
            guard builtinProvider(id),
                  DisplayEffectsPolicy.hdrReady(preference: true, potential: potential) else {
                return .init(canBoost: false, requiresModeSwitch: false, reason: L10n.text("This built-in display has no EDR headroom."))
            }
            return .init(canBoost: true, requiresModeSwitch: false, reason: nil)
        }
        guard !builtinProvider(id), let display = mpDisplay(for: id), supportsHDR(display),
              let preference = preference(display) else {
            return .init(canBoost: false, requiresModeSwitch: false, reason: L10n.text("HDR mode control is unavailable for this display."))
        }
        return .init(canBoost: true, requiresModeSwitch: !preference, reason: nil)
    }

    func enable(for id: UInt32, isBuiltin: Bool) async throws {
        try Task.checkCancellation()
        let support = capability(for: id, isBuiltin: isBuiltin)
        guard support.canBoost else { throw DisplayEffectsError.unavailable(support.reason ?? L10n.text("HDR is unavailable.")) }
        guard let uuid = uuidProvider(id) else { throw DisplayEffectsError.displayChanged }
        if isBuiltin { return }
        guard let display = mpDisplay(for: id), let original = preference(display) else {
            throw DisplayEffectsError.unavailable(L10n.text("The HDR preference cannot be read."))
        }
        if let owned = changes[id] {
            guard owned.uuid == uuid, original else {
                changes.removeValue(forKey: id)
                throw DisplayEffectsError.ownershipConflict(L10n.text("Another writer changed the HDR preference."))
            }
        }
        let token = UUID()
        requests[id] = token
        defer {
            if requests[id] == token { requests.removeValue(forKey: id) }
        }
        if let previous = changes[id] {
            changes[id] = Change(uuid: previous.uuid, original: previous.original, token: token)
        }
        if !original {
            try Task.checkCancellation()
            guard requests[id] == token else { throw CancellationError() }
            guard uuidProvider(id) == uuid else { throw DisplayEffectsError.displayChanged }
            let change = Change(uuid: uuid, original: original, token: token)
            changes[id] = change
            do {
                try Task.checkCancellation()
                guard requests[id] == token else { throw CancellationError() }
                try setPreference(true, display: display, id: id, uuid: uuid)
            }
            catch { changes.removeValue(forKey: id); throw error }
        }
        do {
            var observedHDR = original
            // Never block the main actor while WindowServer performs a mode switch.
            for _ in 0..<40 {
                try Task.checkCancellation()
                guard uuidProvider(id) == uuid else { throw DisplayEffectsError.displayChanged }
                guard requests[id] == token else { throw CancellationError() }
                guard let live = mpDisplay(for: id), let active = preference(live) else {
                    throw DisplayEffectsError.unavailable(L10n.text("The HDR preference could not be read during activation."))
                }
                if active { observedHDR = true }
                else if observedHDR { throw DisplayEffectsError.ownershipConflict(L10n.text("The HDR preference changed during activation.")) }
                // HDR link readiness does not depend on another EDR rendering
                // context already having activated current headroom.
                if active, let potential = potentialProvider(id),
                   DisplayEffectsPolicy.hdrReady(preference: true, potential: potential) { return }
                try await Task.sleep(for: .milliseconds(50))
            }
            throw DisplayEffectsError.unavailable(L10n.text("HDR mode did not provide brightness headroom within two seconds."))
        } catch {
            // Mode switching itself can replace gamma. Only the controller can
            // authorize rollback after validating its SDR/HDR calibration chain.
            // Keep the mode change owned for that explicit recovery decision.
            throw error
        }
    }

    func headroom(for id: UInt32) -> Double {
        guard let screen = DisplayEffectsIdentity.screen(for: id) else { return 1 }
        let value = Double(screen.maximumExtendedDynamicRangeColorComponentValue)
        let potential = Double(screen.maximumPotentialExtendedDynamicRangeColorComponentValue)
        guard value.isFinite, potential.isFinite else { return 1 }
        return min(16, max(1, min(value, potential)))
    }

    func mode(for id: UInt32) -> Bool? {
        guard uuidProvider(id) != nil else { return nil }
        if builtinProvider(id) { return false }
        guard let display = mpDisplay(for: id) else { return nil }
        return preference(display)
    }

    /// Synchronous best effort for termination. A setter returning is not proof
    /// that the system accepted the preference; keep ownership until a fresh
    /// snapshot confirms it so shutdown/recovery can retry an unconfirmed change.
    func restore(for id: UInt32) throws {
        guard let owned = try requestRestoration(for: id) else { return }
        if try restorationConfirmed(for: id, owned: owned) { return }
        throw DisplayEffectsError.unavailable(L10n.text("HDR restoration was requested but the original preference is not yet confirmed."))
    }

    /// Interactive disable waits for independent state to confirm restoration.
    /// Failed/cancelled/timeout requests retain ownership for explicit recovery.
    func restoreAndWait(for id: UInt32) async throws {
        try Task.checkCancellation()
        guard let owned = try requestRestoration(for: id) else { return }
        let token = UUID()
        requests[id] = token
        defer {
            if requests[id] == token { requests.removeValue(forKey: id) }
        }
        for _ in 0..<40 {
            try Task.checkCancellation()
            guard requests[id] == token, changes[id]?.token == owned.token else { throw CancellationError() }
            if try restorationConfirmed(for: id, owned: owned) { return }
            try await Task.sleep(for: .milliseconds(50))
        }
        throw DisplayEffectsError.unavailable(L10n.text("HDR restoration did not confirm the original preference within two seconds."))
    }

    private func requestRestoration(for id: UInt32) throws -> Change? {
        requests.removeValue(forKey: id)
        guard let owned = changes[id] else { return nil }
        guard uuidProvider(id) == owned.uuid else {
            changes.removeValue(forKey: id)
            throw DisplayEffectsError.displayChanged
        }
        guard let display = mpDisplay(for: id), let current = preference(display) else {
            throw DisplayEffectsError.unavailable(L10n.text("The owned HDR preference cannot be read for restoration."))
        }
        // An external change that already restored the baseline needs no write.
        if current == owned.original {
            changes.removeValue(forKey: id)
            return nil
        }
        try setPreference(owned.original, display: display, id: id, uuid: owned.uuid)
        return owned
    }

    private func restorationConfirmed(for id: UInt32, owned: Change) throws -> Bool {
        guard uuidProvider(id) == owned.uuid else {
            changes.removeValue(forKey: id)
            throw DisplayEffectsError.displayChanged
        }
        guard let display = mpDisplay(for: id), let current = preference(display) else {
            throw DisplayEffectsError.unavailable(L10n.text("The HDR preference cannot be verified after restoration."))
        }
        guard current == owned.original else { return false }
        changes.removeValue(forKey: id)
        return true
    }

    var ownedDisplayIDs: Set<UInt32> { Set(changes.keys).union(requests.keys) }

    private func mpDisplay(for id: UInt32) -> NSObject? { displayProvider(id) }

    private func supportsHDR(_ display: NSObject) -> Bool {
        guard display.responds(to: NSSelectorFromString("hasHDRModes")),
              display.responds(to: NSSelectorFromString("setPreferHDRModes:")) else { return false }
        return (display.value(forKey: "hasHDRModes") as? NSNumber)?.boolValue == true
    }

    private func preference(_ display: NSObject) -> Bool? {
        guard display.responds(to: NSSelectorFromString("preferHDRModes")) else { return nil }
        return (display.value(forKey: "preferHDRModes") as? NSNumber)?.boolValue
    }

    private func setPreference(_ value: Bool, display: NSObject, id: UInt32, uuid: String) throws {
        let selector = NSSelectorFromString("setPreferHDRModes:")
        guard uuidProvider(id) == uuid else { throw DisplayEffectsError.displayChanged }
        guard display.responds(to: selector) else { throw DisplayEffectsError.unavailable(L10n.text("The HDR mode setter is unavailable.")) }
        typealias Setter = @convention(c) (NSObject, Selector, Bool) -> Void
        unsafeBitCast(display.method(for: selector), to: Setter.self)(display, selector, value)
    }
}
