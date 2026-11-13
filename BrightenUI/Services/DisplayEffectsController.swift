import AppKit
import BrightenCore
import CoreGraphics
import Darwin
import ApplicationServices

enum DisplayEffectsError: LocalizedError {
    case invalidInput
    case displayChanged
    case unavailable(String)
    case ownershipConflict(String)
    case coreGraphics(String, Int32)

    var errorDescription: String? {
        switch self {
        case .invalidInput: L10n.text("The display effect contains an invalid value or overlapping layers.")
        case .displayChanged: L10n.text("The display disconnected or its identity changed; stale effects were discarded.")
        case .unavailable(let reason), .ownershipConflict(let reason): reason
        case .coreGraphics(let operation, let code): L10n.text("%@ failed (CoreGraphics %d).", operation, code)
        }
    }
}

@MainActor
enum DisplayEffectsIdentity {
    static func uuid(for id: UInt32) -> String? {
        guard CGDisplayIsOnline(id) != 0, let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue(),
              let string = CFUUIDCreateString(nil, uuid) else { return nil }
        return string as String
    }

    static func screen(for id: UInt32) -> NSScreen? {
        NSScreen.screens.first { $0.displayID == id }
    }

    static func makePanel(screen: NSScreen) -> DisplayEffectsPanel {
        let window = DisplayEffectsPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
                                         backing: .buffered, defer: false, screen: screen)
        window.isReleasedWhenClosed = false
        window.backgroundColor = .clear
        window.isOpaque = false
        window.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
        window.ignoresMouseEvents = true
        window.collectionBehavior = [.stationary, .canJoinAllSpaces, .ignoresCycle, .canJoinAllApplications, .fullScreenAuxiliary]
        window.hasShadow = false
        window.hidesOnDeactivate = false
        window.isFloatingPanel = false
        window.animationBehavior = .none
        return window
    }
}

@MainActor
final class DisplayEffectsController {
    private struct GammaOwnership {
        let uuid: String
        let baseline: DisplayTransferTable
        var applied: DisplayTransferTable
    }
    private struct Shade {
        let uuid: String
        let window: DisplayEffectsPanel
    }

    private struct HDRCalibrationOwnership {
        let uuid: String
        let token: UUID
        let sdrBaseline: DisplayTransferTable
        var hdrNeutral: DisplayTransferTable?
        var resetPrepared = false
        var conflict = false

        var chain: DisplayEffectsHDRCalibration? {
            hdrNeutral.map { DisplayEffectsHDRCalibration(uuid: uuid, sdrBaseline: sdrBaseline, hdrNeutral: $0) }
        }
    }

    private var gamma: [UInt32: GammaOwnership] = [:]
    private var shades: [UInt32: Shade] = [:]
    private var hdrCalibrations: [UInt32: HDRCalibrationOwnership] = [:]
    private let edr = EDRBrightnessOverlay()
    private let hdr = HDRModeBridge()
    private var screenObserver: NSObjectProtocol?

    init() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.screenParametersChanged() }
        }
    }

    isolated deinit {
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        _ = restoreAll()
    }

    func hdrCapability(for displayID: UInt32, isBuiltin: Bool) -> DisplayHDRCapability {
        hdr.capability(for: displayID, isBuiltin: isBuiltin)
    }

    func enableHDR(for displayID: UInt32, isBuiltin: Bool) async throws {
        try Task.checkCancellation()
        if isBuiltin { try await hdr.enable(for: displayID, isBuiltin: true); return }
        guard let uuid = DisplayEffectsIdentity.uuid(for: displayID), let mode = hdr.mode(for: displayID) else {
            throw DisplayEffectsError.displayChanged
        }
        if let existing = hdrCalibrations[displayID] {
            guard existing.uuid == uuid else {
                hdrCalibrations.removeValue(forKey: displayID)
                throw DisplayEffectsError.displayChanged
            }
            guard !existing.conflict, existing.hdrNeutral != nil, mode else {
                throw DisplayEffectsError.ownershipConflict(L10n.text("An earlier HDR calibration transition requires recovery before another enable."))
            }
            try await hdr.enable(for: displayID, isBuiltin: false)
            return
        }
        // An already-HDR display belongs to its existing mode owner. Only a
        // transition we initiate from SDR captures a new restoration baseline.
        if mode { try await hdr.enable(for: displayID, isBuiltin: false); return }
        let baseline = try readTable(for: displayID)
        guard DisplayEffectsIdentity.uuid(for: displayID) == uuid else { throw DisplayEffectsError.displayChanged }
        let token = UUID()
        hdrCalibrations[displayID] = HDRCalibrationOwnership(uuid: uuid, token: token, sdrBaseline: baseline)
        do {
            try await hdr.enable(for: displayID, isBuiltin: false)
            try captureHDRNeutral(for: displayID, uuid: uuid, token: token)
        } catch {
            // Failed activation cannot establish that a newly observed table is
            // our neutral HDR profile rather than another writer's calibration.
            // Keep the saved SDR snapshot and mode ownership, without changing
            // the mode/table or claiming an unverified HDR-neutral baseline.
            throw error
        }
    }

    func disableHDR(for displayID: UInt32) async throws {
        // Mode switching itself can replace calibration. Stop before the switch
        // if another writer broke the chain, preserving that writer's table.
        removeShade(for: displayID)
        edr.remove(for: displayID)
        try prepareHDRCalibrationReset(for: displayID)
        try restoreGamma(for: displayID)
        try verifyHDRNeutralBeforeReset(for: displayID)
        try await hdr.restoreAndWait(for: displayID)
        try restoreSDRCalibration(for: displayID)
    }

    func currentHeadroom(for displayID: UInt32) -> Double { hdr.headroom(for: displayID) }
    func hdrMode(for displayID: UInt32) -> Bool? { hdr.mode(for: displayID) }

    func apply(displayID: UInt32, gammaFactor: Double?, shadeOpacity: Double?, edrFactor: Double?) throws {
        guard [gammaFactor, shadeOpacity, edrFactor].compactMap({ $0 }).allSatisfy(\.isFinite),
              gammaFactor.map({ $0 >= 0.05 && $0 <= 16 }) ?? true,
              shadeOpacity.map({ $0 >= 0 && $0 <= 0.95 }) ?? true,
              edrFactor.map({ $0 >= 1 && $0 <= 16 }) ?? true else { throw DisplayEffectsError.invalidInput }
        let gammaActive = gammaFactor.map { $0 != 1 } ?? false
        let shadeActive = shadeOpacity.map { $0 > 0 } ?? false
        let edrActive = edrFactor.map { $0 > 1 } ?? false
        guard [gammaActive, shadeActive, edrActive].filter({ $0 }).count <= 1 else { throw DisplayEffectsError.invalidInput }
        // Always remove the old layer before introducing a different one.
        if !shadeActive { removeShade(for: displayID) }
        if edrFactor == nil { edr.remove(for: displayID) }
        if !gammaActive { try restoreGamma(for: displayID) }
        if gammaActive, let gammaFactor {
            do { try applyGamma(gammaFactor, for: displayID) }
            catch let gammaError {
                // A display can refuse or clamp the gamma table (external panels,
                // some HDR states). Fall back to the shade overlay so the user's
                // dimming request still lands instead of the write failing outright.
                guard shadeOpacity == nil, gammaFactor < 1 else { throw gammaError }
                let opacity = 1 - gammaFactor
                guard opacity <= 0.95 else { throw gammaError }
                try applyShade(opacity, for: displayID)
            }
        }
        if shadeActive, let shadeOpacity { try applyShade(shadeOpacity, for: displayID) }
        if let edrFactor { try edr.setFactor(edrFactor, for: displayID) }
    }

    func restore(displayID: UInt32) throws {
        removeShade(for: displayID)
        edr.remove(for: displayID)
        try prepareHDRCalibrationReset(for: displayID)
        try restoreGamma(for: displayID)
        try verifyHDRNeutralBeforeReset(for: displayID)
        try hdr.restore(for: displayID)
        try restoreSDRCalibration(for: displayID)
    }

    func restoreAll() -> [String] {
        let ids = Set(gamma.keys).union(shades.keys).union(edr.ownedDisplayIDs).union(hdr.ownedDisplayIDs).union(hdrCalibrations.keys)
        var failures: [String] = []
        for id in ids.sorted() {
            do { try restore(displayID: id) }
            catch { failures.append(L10n.text("Display %u: %@", id, error.localizedDescription)) }
        }
        return failures
    }

    func restoreAllAndWait() async -> [String] {
        let ids = Set(gamma.keys).union(shades.keys).union(edr.ownedDisplayIDs).union(hdr.ownedDisplayIDs).union(hdrCalibrations.keys)
        var failures: [String] = []
        for id in ids.sorted() {
            do { try await disableHDR(for: id) }
            catch { failures.append(L10n.text("Display %u: %@", id, error.localizedDescription)) }
        }
        return failures
    }

    private func captureHDRNeutral(for id: UInt32, uuid: String, token: UUID) throws {
        guard hdrCalibrations[id]?.token == token else { throw CancellationError() }
        guard DisplayEffectsIdentity.uuid(for: id) == uuid else {
            hdrCalibrations.removeValue(forKey: id)
            throw DisplayEffectsError.displayChanged
        }
        guard hdr.mode(for: id) == true else { throw DisplayEffectsError.unavailable(L10n.text("HDR mode is not confirmed while capturing its calibration.")) }
        let neutral = try readTable(for: id)
        guard DisplayEffectsIdentity.uuid(for: id) == uuid, hdrCalibrations[id]?.token == token else {
            throw DisplayEffectsError.displayChanged
        }
        hdrCalibrations[id]?.hdrNeutral = neutral
    }

    private func prepareHDRCalibrationReset(for id: UInt32) throws {
        guard let owned = hdrCalibrations[id] else { return }
        guard DisplayEffectsIdentity.uuid(for: id) == owned.uuid else {
            hdrCalibrations.removeValue(forKey: id)
            throw DisplayEffectsError.displayChanged
        }
        guard !owned.conflict else {
            throw DisplayEffectsError.ownershipConflict(L10n.text("Another writer changed calibration during HDR; automatic mode and profile restoration were withheld."))
        }
        let live = try readTable(for: id)
        if hdr.mode(for: id) == false, live.isApproximatelyEqual(to: owned.sdrBaseline) {
            hdrCalibrations.removeValue(forKey: id)
            return
        }
        guard let chain = owned.chain else {
            throw DisplayEffectsError.unavailable(L10n.text("The original SDR profile was saved, but the HDR calibration transition could not be observed safely."))
        }
        let software = gamma[id].flatMap { $0.uuid == owned.uuid ? $0.applied : nil }
        guard chain.ownsBeforeModeReset(current: live, softwareOutput: software) else {
            hdrCalibrations[id]?.conflict = true
            throw DisplayEffectsError.ownershipConflict(L10n.text("Another writer changed calibration during HDR; its live profile and mode were preserved."))
        }
    }

    private func verifyHDRNeutralBeforeReset(for id: UInt32) throws {
        guard let owned = hdrCalibrations[id], !owned.resetPrepared else { return }
        guard DisplayEffectsIdentity.uuid(for: id) == owned.uuid else {
            hdrCalibrations.removeValue(forKey: id)
            throw DisplayEffectsError.displayChanged
        }
        guard let neutral = owned.hdrNeutral, try readTable(for: id).isApproximatelyEqual(to: neutral) else {
            hdrCalibrations[id]?.conflict = true
            throw DisplayEffectsError.ownershipConflict(L10n.text("The HDR neutral calibration changed before mode restoration; its live profile was preserved."))
        }
        hdrCalibrations[id]?.resetPrepared = true
    }

    private func restoreSDRCalibration(for id: UInt32) throws {
        guard let owned = hdrCalibrations[id] else { return }
        guard DisplayEffectsIdentity.uuid(for: id) == owned.uuid else {
            hdrCalibrations.removeValue(forKey: id)
            throw DisplayEffectsError.displayChanged
        }
        guard !owned.conflict, owned.resetPrepared, let chain = owned.chain else {
            throw DisplayEffectsError.ownershipConflict(L10n.text("The SDR calibration ownership chain could not be verified."))
        }
        guard hdr.mode(for: id) == false else {
            throw DisplayEffectsError.unavailable(L10n.text("The original SDR calibration is waiting for verified HDR mode restoration."))
        }
        let live = try readTable(for: id)
        // The OS may already have restored the original profile itself.
        if live.isApproximatelyEqual(to: owned.sdrBaseline) {
            hdrCalibrations.removeValue(forKey: id)
            return
        }
        guard let baseline = chain.restorationTable(displayUUID: DisplayEffectsIdentity.uuid(for: id), hdrMode: hdr.mode(for: id), current: live) else {
            hdrCalibrations[id]?.conflict = true
            throw DisplayEffectsError.ownershipConflict(L10n.text("Calibration changed after the HDR mode reset; the saved SDR profile was not written over the live table."))
        }
        try writeTable(baseline, for: id, uuid: owned.uuid)
        hdrCalibrations.removeValue(forKey: id)
    }

    private func applyGamma(_ factor: Double, for id: UInt32) throws {
        guard let uuid = DisplayEffectsIdentity.uuid(for: id) else { throw DisplayEffectsError.displayChanged }
        if let existing = gamma[id], existing.uuid != uuid {
            gamma.removeValue(forKey: id)
            throw DisplayEffectsError.displayChanged
        }
        let live = try readTable(for: id)
        var owned: GammaOwnership
        if let existing = gamma[id] {
            guard live.isApproximatelyEqual(to: existing.applied) else {
                gamma.removeValue(forKey: id)
                throw DisplayEffectsError.ownershipConflict(L10n.text("Another writer replaced the gamma table; its calibration was preserved."))
            }
            owned = existing
        } else {
            owned = GammaOwnership(uuid: uuid, baseline: live, applied: live)
        }
        let table = try owned.baseline.scaled(by: factor)
        gamma[id] = owned
        try writeTable(table, for: id, uuid: uuid)
        // Store expected output before readback so cleanup can still attempt a
        // conservative match if readback itself fails.
        owned.applied = table
        gamma[id] = owned
        let readback = try readTable(for: id)
        guard readback.isApproximatelyEqual(to: table) else {
            if factor > 1, readback.isApproximatelyEqual(to: table.clampedToSDR()) {
                // A known clipping implementation changed our table. Own that
                // exact readback long enough to restore the saved profile.
                owned.applied = readback
                gamma[id] = owned
                try restoreGamma(for: id)
                throw DisplayEffectsError.unavailable(L10n.text("This display clipped HDR gamma values; its original calibration was restored."))
            }
            gamma.removeValue(forKey: id)
            throw DisplayEffectsError.ownershipConflict(L10n.text("The gamma table changed after the write; restoration was withheld to preserve the live calibration."))
        }
    }

    private func restoreGamma(for id: UInt32) throws {
        guard let owned = gamma[id] else { return }
        guard DisplayEffectsIdentity.uuid(for: id) == owned.uuid else {
            gamma.removeValue(forKey: id)
            throw DisplayEffectsError.displayChanged
        }
        let live = try readTable(for: id)
        guard live.isApproximatelyEqual(to: owned.applied) else {
            gamma.removeValue(forKey: id)
            throw DisplayEffectsError.ownershipConflict(L10n.text("Another writer replaced the gamma table; its calibration was preserved."))
        }
        try writeTable(owned.baseline, for: id, uuid: owned.uuid)
        gamma.removeValue(forKey: id)
    }

    private func readTable(for id: UInt32) throws -> DisplayTransferTable {
        let capacity = CGDisplayGammaTableCapacity(id)
        guard capacity > 0, capacity <= 65_536 else { throw DisplayEffectsError.unavailable(L10n.text("The display gamma table is unavailable.")) }
        var red = [CGGammaValue](repeating: 0, count: Int(capacity))
        var green = red
        var blue = red
        var count: UInt32 = 0
        let result = CGGetDisplayTransferByTable(id, capacity, &red, &green, &blue, &count)
        guard result == .success else { throw DisplayEffectsError.coreGraphics(L10n.text("Reading the gamma table"), result.rawValue) }
        guard count > 0, count <= capacity else { throw DisplayEffectsError.unavailable(L10n.text("The display returned an invalid gamma table size.")) }
        return try DisplayTransferTable(red: Array(red.prefix(Int(count))), green: Array(green.prefix(Int(count))), blue: Array(blue.prefix(Int(count))))
    }

    private func writeTable(_ table: DisplayTransferTable, for id: UInt32, uuid: String) throws {
        guard DisplayEffectsIdentity.uuid(for: id) == uuid else { throw DisplayEffectsError.displayChanged }
        let result = table.red.withUnsafeBufferPointer { red in
            table.green.withUnsafeBufferPointer { green in
                table.blue.withUnsafeBufferPointer { blue in
                    CGSetDisplayTransferByTable(id, UInt32(table.sampleCount), red.baseAddress!, green.baseAddress!, blue.baseAddress!)
                }
            }
        }
        guard result == .success else { throw DisplayEffectsError.coreGraphics(L10n.text("Writing the gamma table"), result.rawValue) }
    }

    private func applyShade(_ opacity: Double, for id: UInt32) throws {
        guard let uuid = DisplayEffectsIdentity.uuid(for: id), let screen = DisplayEffectsIdentity.screen(for: id) else {
            removeShade(for: id)
            throw DisplayEffectsError.displayChanged
        }
        if let shade = shades[id], shade.uuid != uuid {
            removeShade(for: id)
            throw DisplayEffectsError.displayChanged
        }
        if shades[id] == nil {
            let window = DisplayEffectsIdentity.makePanel(screen: screen)
            window.backgroundColor = .black
            window.alphaValue = opacity
            shades[id] = Shade(uuid: uuid, window: window)
            window.orderFrontRegardless()
        }
        shades[id]?.window.setFrame(screen.frame, display: true)
        shades[id]?.window.alphaValue = opacity
    }

    private func removeShade(for id: UInt32) {
        guard let shade = shades.removeValue(forKey: id) else { return }
        shade.window.alphaValue = 0
        shade.window.orderOut(nil)
        shade.window.close()
    }

    private func screenParametersChanged() {
        for (id, owned) in gamma where DisplayEffectsIdentity.uuid(for: id) != owned.uuid {
            gamma.removeValue(forKey: id)
        }
        for (id, shade) in shades {
            guard DisplayEffectsIdentity.uuid(for: id) == shade.uuid,
                  let screen = DisplayEffectsIdentity.screen(for: id) else { removeShade(for: id); continue }
            shade.window.setFrame(screen.frame, display: true)
        }
    }
}
