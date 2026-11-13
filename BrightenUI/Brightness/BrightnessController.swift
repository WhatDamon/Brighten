import AppKit
import BrightenCore
import BrightenHardware
import Observation

@MainActor
@Observable
final class BrightnessController {
    private(set) var devices: [UInt32: DisplayBrightnessState] = [:]
    private(set) var isLoading = true
    @ObservationIgnored private let hardware: any BrightnessHardwareProviding
    @ObservationIgnored private let effects: any BrightnessEffectsProviding
    @ObservationIgnored private let preferencesStore: BrightnessPreferencesStore
    @ObservationIgnored private let osd: any BrightnessOSDProviding
    @ObservationIgnored private var generation = UUID()
    @ObservationIgnored private var pending: [UInt32: Double] = [:]
    @ObservationIgnored private var writers: [UInt32: Task<Void, Never>] = [:]
    @ObservationIgnored private var writerTokens: [UInt32: UUID] = [:]
    @ObservationIgnored private var modeTasks: [UInt32: Task<Void, Never>] = [:]
    @ObservationIgnored private var requestRevisions: [UInt32: UInt64] = [:]
    @ObservationIgnored private var readingTokens: [UInt32: BrightnessReadToken] = [:]
    @ObservationIgnored var onTopologyChanging: (@MainActor () -> Void)?
    @ObservationIgnored var onTopologyChanged: (@MainActor () -> Void)?
    @ObservationIgnored var onManualAdjustment: (@MainActor (UInt32) -> Void)?
    @ObservationIgnored private var heartbeat: Task<Void, Never>?
    @ObservationIgnored private var screenObserver: NSObjectProtocol?
    @ObservationIgnored private var wakeObserver: NSObjectProtocol?
    @ObservationIgnored private var isShuttingDown = false

    // MARK: - Lifecycle

    init(osd: any BrightnessOSDProviding,
         hardware: any BrightnessHardwareProviding = DisplayHardware(),
         effects: any BrightnessEffectsProviding = DisplayEffectsController(),
         preferencesStore: BrightnessPreferencesStore = .init(), startAutomatically: Bool = true) {
        self.osd = osd
        self.hardware = hardware
        self.effects = effects
        self.preferencesStore = preferencesStore
        osd.onLevelChange = { [weak self] id, level in self?.setBrightness(level, for: id) }
        guard startAutomatically else { return }
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in await self?.screenParametersChanged() }
        }
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in await self?.refresh() }
        }
        Task { [weak self] in await self?.refresh() }
        heartbeat = Task { [weak self] in
            var tick = 0
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(500)) } catch { return }
                guard let self else { return }
                self.updateBoostLayers()
                tick += 1
                if tick % 4 == 0 {
                    await self.synchronizeHDRModes()
                }
            }
        }
    }

    // MARK: - Display discovery

    func refresh() async {
        guard !isShuttingDown else { return }
        generation = UUID()
        let current = generation
        let oldWork = Array(writers.values) + Array(modeTasks.values)
        for task in oldWork { task.cancel() }
        writers.removeAll(); writerTokens.removeAll(); modeTasks.removeAll()
        pending.removeAll(); requestRevisions.removeAll(); readingTokens.removeAll()
        isLoading = true
        onTopologyChanging?()
        osd.hide()
        for task in oldWork { await task.value }
        guard current == generation else { return }
        let restorationErrors = await effects.restoreAllAndWait()
        guard current == generation else { return }
        let connected = await hardware.scan()
        guard current == generation else { return }
        devices = Dictionary(uniqueKeysWithValues: connected.map { device in
            let preferences = preferencesStore.load(uuid: device.uuid)
            let capability = effects.hdrCapability(for: device.id, isBuiltin: device.isBuiltin)
            let hdrMode = effects.hdrMode(for: device.id)
            let level = hdrMode == true ? 1 : device.reading.map {
                BrightnessPipeline.logicalLevel(hardware: $0.normalized, preferences: preferences)
            } ?? 1
            let unresolvedMode = !device.isBuiltin && hdrMode == nil
            // Keep a recorded activation failure across refreshes: it gates the
            // "Extra brightness" toggle, and losing it here would re-offer a
            // capability that just failed. Only an explicit setHDRBoost clears it.
            let previousFailure = self.devices[device.id]?.hdrFailureReason
            return (device.id, DisplayBrightnessState(
                hardware: device, confirmed: device.reading, level: level, confirmedLevel: level,
                preferences: preferences,
                hdrCapability: capability,
                externalHDRActive: !device.isBuiltin && hdrMode == true,
                needsHDRRecovery: !restorationErrors.isEmpty || unresolvedMode,
                hdrFailureReason: unresolvedMode ? previousFailure : nil,
                error: restorationErrors.first ?? (unresolvedMode
                    ? L10n.text("The display HDR mode could not be confirmed. Brightness writes are paused.") : device.canControl ? device.error : nil)
            ))
        })
        isLoading = false
        onTopologyChanged?()
    }

    // MARK: - Brightness requests

    func setBrightness(_ requested: Double, for id: UInt32, isAutomatic: Bool = false, force: Bool = false,
                       feedback: BrightnessFeedback = .osd) {
        guard !isShuttingDown, !isLoading, requested.isFinite, var state = devices[id], state.canControl,
              !state.isChangingMode else { return }
        let previous = state.level
        let hadError = state.error != nil
        requestRevisions[id, default: 0] &+= 1
        state.level = min(state.maximumLevel, max(0, requested))
        state.error = nil
        devices[id] = state
        if !isAutomatic {
            switch feedback {
            case .osd:
                osd.show(value: requested, for: id, previousValue: previous, maximum: state.maximumLevel)
            case .none:
                osd.hide()
            }
            onManualAdjustment?(id)
        }
        guard force || state.level != previous || hadError else { return }
        pending[id] = state.level
        devices[id]?.isWriting = true
        startWriter(for: id)
    }

    // MARK: - Serialized writes and verification

    private func startWriter(for id: UInt32) {
        guard writers[id] == nil else { return }
        let topology = generation
        let token = UUID()
        writerTokens[id] = token
        writers[id] = Task { [weak self] in
            guard let self else { return }
            defer {
                if self.generation == topology, self.writerTokens[id] == token {
                    self.writers[id] = nil
                    self.writerTokens[id] = nil
                    self.devices[id]?.isWriting = false
                }
            }
            do {
                // An in-flight DDC transaction already provides backpressure:
                // start immediately and keep only the latest pending target.
                if self.devices[id]?.usesDDCBrightness != true {
                    try await Task.sleep(for: .milliseconds(35))
                }
                while self.generation == topology, let target = self.pending.removeValue(forKey: id) {
                    try Task.checkCancellation()
                    guard let state = self.devices[id] else { return }
                    var samples = state.preferences.smoothTransitions && !state.usesDDCBrightness
                        ? BrightnessTransition.samples(from: state.confirmedLevel, to: target) : [target]
                    if samples.isEmpty { samples = [target] }
                    for sample in samples {
                        try Task.checkCancellation()
                        guard self.generation == topology else { return }
                        if self.pending[id] != nil { break }
                        do { try await self.apply(sample, for: id, topology: topology) }
                        catch {
                            try Task.checkCancellation()
                            guard self.generation == topology else { return }
                            // A newer request may still succeed after an older
                            // transient failure; leave it for the next pump turn.
                            if self.pending[id] != nil { break }
                            throw error
                        }
                        if self.pending[id] == nil, sample == target {
                            let confirmed = self.devices[id]?.confirmedLevel ?? target
                            self.devices[id]?.level = confirmed
                            if self.osd.displayID == id, self.osd.isVisible {
                                self.osd.update(value: confirmed)
                            }
                        }
                        if sample != target { try await Task.sleep(for: .milliseconds(35)) }
                    }
                }
            } catch {
                guard !Task.isCancelled, self.generation == topology else { return }
                self.pending[id] = nil
                let rollbackLevel = self.devices[id]?.confirmedLevel ?? 0
                self.devices[id]?.level = rollbackLevel
                self.devices[id]?.error = error.localizedDescription
                if self.osd.displayID == id { self.osd.hide() }
            }
        }
    }

    private func output(for level: Double, state: DisplayBrightnessState) -> BrightnessOutput? {
        BrightnessPipeline.output(
            level: level, preferences: state.preferences, hardwareAvailable: state.hardware.canControl,
            nativeDisplay: state.hardware.isBuiltin, hdrBoostEnabled: state.hdrBoostEnabled,
            headroom: effects.currentHeadroom(for: state.hardware.id), externalHDRActive: state.externalHDRActive
        )
    }

    private func apply(_ level: Double, for id: UInt32, topology: UUID) async throws {
        guard let state = devices[id], let output = output(for: level, state: state) else { return }
        var actual = state.confirmed
        if let hardwareLevel = output.hardwareLevel {
            let requestedRaw = try actual?.rawValue(for: hardwareLevel)
            if actual == nil || requestedRaw != actual?.current {
                do { actual = try await hardware.write(displayID: id, level: hardwareLevel) }
                catch {
                    try Task.checkCancellation()
                    guard generation == topology else { throw CancellationError() }
                    // The command may have reached the panel even though its
                    // verification failed. Read once before presenting rollback.
                    if let fresh = try? await hardware.read(displayID: id), generation == topology {
                        devices[id]?.confirmed = fresh
                        if !state.hasSoftwareOutput {
                            devices[id]?.confirmedLevel = BrightnessPipeline.logicalLevel(
                                hardware: fresh.normalized, preferences: state.preferences)
                        }
                    }
                    throw error
                }
            }
        }
        try Task.checkCancellation()
        guard generation == topology else { throw CancellationError() }
        // A verified hardware result survives a later software-layer failure.
        devices[id]?.confirmed = actual
        do {
            try effects.apply(displayID: id, gammaFactor: output.gammaFactor,
                              shadeOpacity: output.shadeOpacity, edrFactor: output.edrFactor)
        } catch {
            // If cleanup itself fails, retain the last known output and report
            // both failures instead of claiming the display has been restored.
            do { try effects.apply(displayID: id, gammaFactor: nil, shadeOpacity: nil, edrFactor: nil) }
            catch let cleanupError {
                throw BrightnessControlError.cleanup(error.localizedDescription, cleanupError.localizedDescription)
            }
            devices[id]?.hasSoftwareOutput = false
            if let actual, !state.externalHDRActive, !state.hdrBoostEnabled {
                devices[id]?.confirmedLevel = BrightnessPipeline.logicalLevel(
                    hardware: actual.normalized, preferences: state.preferences)
            } else { devices[id]?.confirmedLevel = 1 }
            throw error
        }
        let software = output.gammaFactor != nil || output.shadeOpacity != nil || output.edrFactor != nil
        devices[id]?.hasSoftwareOutput = software
        devices[id]?.confirmedLevel = software || state.hdrBoostEnabled || state.externalHDRActive ? level : actual.map { reading in
            // The exact logical stop can fall between hardware integer codes.
            // A matching code verifies the target; inverse-mapping it would
            // replace e.g. 56.25% with 56% and pull the OSD inside a segment.
            if let hardwareLevel = output.hardwareLevel,
               (try? reading.rawValue(for: hardwareLevel)) == reading.current { return level }
            return BrightnessPipeline.logicalLevel(hardware: reading.normalized, preferences: state.preferences)
        } ?? level
        devices[id]?.error = nil
    }

    // MARK: - Directional steps

    func step(_ direction: BrightnessDirection, fine: Bool = false, for id: UInt32,
              feedback: BrightnessFeedback = .osd) {
        guard let state = devices[id], let target = BrightnessPipeline.next(
            from: state.level, direction: direction, fine: fine,
            hardwareMaximum: state.confirmed?.maximum ?? 10_000, preferences: state.preferences,
            hardwareAvailable: state.hardware.canControl, nativeDisplay: state.hardware.isBuiltin,
            hdrBoostEnabled: state.hdrBoostEnabled, headroom: effects.currentHeadroom(for: id),
            externalHDRActive: state.externalHDRActive
        ) else { return }
        setBrightness(target, for: id, feedback: feedback)
    }

    // MARK: - Preferences and HDR mode changes

    func setPreferences(_ preferences: BrightnessPreferences, for id: UInt32) {
        guard !isShuttingDown, !isLoading, let state = devices[id], !state.isChangingMode, !state.hdrBoostEnabled,
              !state.needsHDRRecovery else { return }
        if preferences.curveExponent == state.preferences.curveExponent,
           preferences.softwareDimming == state.preferences.softwareDimming {
            do {
                try preferencesStore.save(preferences, uuid: state.hardware.uuid)
                devices[id]?.preferences = preferences
            } catch { devices[id]?.error = error.localizedDescription }
            return
        }
        let previousWriter = writers[id]
        cancelWriter(for: id)
        devices[id]?.isChangingMode = true
        let topology = generation
        modeTasks[id] = Task { [weak self] in
            guard let self else { return }
            defer {
                if self.generation == topology {
                    self.devices[id]?.isChangingMode = false
                    self.modeTasks[id] = nil
                }
            }
            await previousWriter?.value
            do {
                try Task.checkCancellation()
                guard self.generation == topology else { return }
                var actual = state.confirmed
                if previousWriter != nil, state.hardware.canControl {
                    actual = try await self.hardware.read(displayID: id)
                }
                try Task.checkCancellation()
                guard self.generation == topology else { return }
                try self.effects.restore(displayID: id)
                try self.preferencesStore.save(preferences, uuid: state.hardware.uuid)
                self.devices[id]?.preferences = preferences
                self.devices[id]?.confirmed = actual
                self.devices[id]?.hasSoftwareOutput = false
                let level = state.externalHDRActive ? 1 : actual.map {
                    BrightnessPipeline.logicalLevel(hardware: $0.normalized, preferences: preferences)
                } ?? 1
                self.devices[id]?.level = level
                self.devices[id]?.confirmedLevel = level
                self.devices[id]?.error = nil
                if self.osd.displayID == id { self.osd.hide() }
            } catch {
                if !Task.isCancelled, self.generation == topology {
                    self.devices[id]?.error = error.localizedDescription
                }
            }
        }
    }

    func setHDRBoost(_ enabled: Bool, for id: UInt32) {
        guard !isShuttingDown, !isLoading, let state = devices[id], !state.isChangingMode,
              !enabled || state.hdrFailureReason == nil,
              state.hdrCapability.canBoost || !enabled else { return }
        let previousWriter = writers[id]
        cancelWriter(for: id)
        devices[id]?.isChangingMode = true
        requestRevisions[id, default: 0] &+= 1
        if !enabled {
            devices[id]?.hdrBoostEnabled = false
            devices[id]?.level = min(1, state.level)
            if osd.displayID == id { osd.hide() }
        }
        let topology = generation
        modeTasks[id] = Task { [weak self] in
            guard let self else { return }
            defer {
                if self.generation == topology {
                    self.devices[id]?.isChangingMode = false
                    self.modeTasks[id] = nil
                }
            }
            await previousWriter?.value
            do {
                try Task.checkCancellation()
                guard self.generation == topology else { return }
                if enabled {
                    try self.effects.apply(displayID: id, gammaFactor: nil, shadeOpacity: nil, edrFactor: nil)
                    try await self.effects.enableHDR(for: id, isBuiltin: state.hardware.isBuiltin)
                }
                else { try await self.effects.disableHDR(for: id) }
                try Task.checkCancellation()
                guard self.generation == topology else { return }
                // Disabling is the recovery action, so an unreadable mode must not
                // block it: disableHDR has already restored the SDR calibration and
                // rethrowing here would leave the display permanently uncontrollable.
                // Only activation needs positive confirmation that HDR is live.
                let hdrMode = self.effects.hdrMode(for: id)
                if enabled, hdrMode == nil { throw BrightnessControlError.unknownHDRMode }
                self.devices[id]?.hdrBoostEnabled = enabled
                let capability = self.effects.hdrCapability(for: id, isBuiltin: state.hardware.isBuiltin)
                self.devices[id]?.hdrCapability = capability
                self.devices[id]?.externalHDRActive = !state.hardware.isBuiltin && (hdrMode ?? false)
                self.devices[id]?.needsHDRRecovery = false
                self.devices[id]?.hdrFailureReason = nil
                self.devices[id]?.hasSoftwareOutput = false
                self.devices[id]?.isChangingMode = false
                let target = min(enabled ? 2 : 1, self.devices[id]?.level ?? 1)
                self.setBrightness(target, for: id, force: true)
            } catch {
                guard !Task.isCancelled, self.generation == topology else { return }
                // A partial mode failure leaves no safe assumption about the
                // active link. Explicit restoration must succeed before DDC resumes.
                self.devices[id]?.needsHDRRecovery = true
                if enabled { self.devices[id]?.hdrFailureReason = L10n.text("HDR activation could not be verified. Restore display settings, then read the brightness again.") }
                self.devices[id]?.error = error.localizedDescription
            }
        }
    }

    // MARK: - Hardware synchronization

    func synchronizeReadings() async {
        guard !isLoading else { return }
        let topology = generation
        for id in Array(devices.keys) {
            guard generation == topology, !Task.isCancelled else { return }
            guard devices[id]?.hardware.canControl == true, devices[id]?.isChangingMode == false,
                  devices[id]?.needsHDRRecovery == false,
                  writers[id] == nil, pending[id] == nil, readingTokens[id] == nil else { continue }
            let token = readToken(for: id)
            readingTokens[id] = token
            do {
                let value = try await hardware.read(displayID: id)
                if !Task.isCancelled, token.canAdopt(current: readToken(for: id), hasOutstandingWrite: writers[id] != nil) {
                    let previous = devices[id]?.confirmed
                    devices[id]?.confirmed = value
                    if let state = devices[id], !state.hasSoftwareOutput, !state.hdrBoostEnabled, !state.externalHDRActive {
                        let logical = previous == value ? state.confirmedLevel
                            : BrightnessPipeline.logicalLevel(hardware: value.normalized, preferences: state.preferences)
                        devices[id]?.level = logical
                        devices[id]?.confirmedLevel = logical
                    }
                    devices[id]?.error = nil
                }
            } catch is CancellationError {} catch {
                if !Task.isCancelled, token.canAdopt(current: readToken(for: id), hasOutstandingWrite: writers[id] != nil) {
                    devices[id]?.error = error.localizedDescription
                }
            }
            if readingTokens[id] == token { readingTokens[id] = nil }
        }
    }

    private func readToken(for id: UInt32) -> BrightnessReadToken {
        BrightnessReadToken(topology: generation, request: requestRevisions[id, default: 0])
    }

    private func cancelWriter(for id: UInt32) {
        writers[id]?.cancel(); writers[id] = nil; writerTokens[id] = nil; pending[id] = nil
        devices[id]?.isWriting = false
        requestRevisions[id, default: 0] &+= 1
    }

    private func screenParametersChanged() async {
        guard !isLoading else { return }
        let current = Dictionary(uniqueKeysWithValues: devices.map { ($0.key, $0.value.hardware.signature) })
        if DisplayHardware.connectedSignatures() != current { await refresh() }
        else {
            await synchronizeHDRModes()
            updateBoostLayers()
        }
    }

    func synchronizeHDRModes() async {
        guard !isShuttingDown, !isLoading else { return }
        let topology = generation
        for (id, state) in devices where !state.hardware.isBuiltin && !state.isChangingMode && !state.needsHDRRecovery {
            let capability = effects.hdrCapability(for: id, isBuiltin: false)
            guard let active = effects.hdrMode(for: id) else {
                cancelWriter(for: id)
                devices[id]?.needsHDRRecovery = true
                devices[id]?.error = BrightnessControlError.unknownHDRMode.localizedDescription
                continue
            }
            devices[id]?.hdrCapability = capability
            guard active != state.externalHDRActive else { continue }
            let previousWriter = writers[id]
            cancelWriter(for: id)
            devices[id]?.isChangingMode = true
            devices[id]?.externalHDRActive = active
            devices[id]?.hdrBoostEnabled = false
            await previousWriter?.value
            guard generation == topology, !Task.isCancelled else { return }
            do {
                try effects.restore(displayID: id)
                devices[id]?.hasSoftwareOutput = false
                let reading = !active && state.hardware.canControl ? try await hardware.read(displayID: id) : nil
                guard generation == topology, !Task.isCancelled else { return }
                if let reading { devices[id]?.confirmed = reading }
                let logical = reading.map {
                    BrightnessPipeline.logicalLevel(hardware: $0.normalized, preferences: state.preferences)
                } ?? 1
                devices[id]?.level = logical
                devices[id]?.confirmedLevel = logical
            } catch {
                guard generation == topology, !Task.isCancelled else { return }
                devices[id]?.needsHDRRecovery = true
                devices[id]?.error = error.localizedDescription
            }
            guard generation == topology, !Task.isCancelled else { return }
            devices[id]?.isChangingMode = false
        }
    }

    private func updateBoostLayers() {
        guard !isLoading else { return }
        for (id, state) in devices where state.hdrBoostEnabled && !state.isChangingMode && !state.isWriting {
            guard let output = output(for: state.confirmedLevel, state: state) else { continue }
            do {
                try effects.apply(displayID: id, gammaFactor: output.gammaFactor,
                                  shadeOpacity: output.shadeOpacity, edrFactor: output.edrFactor)
            } catch {
                devices[id]?.hdrBoostEnabled = false
                devices[id]?.needsHDRRecovery = true
                devices[id]?.error = error.localizedDescription
            }
        }
    }

    // MARK: - Keyboard and automatic input

    var acceptsInput: Bool { !isLoading && !isShuttingDown }

    func keyboardTarget(for id: UInt32) -> BrightnessKeyTarget? {
        guard let state = devices[id] else { return nil }
        return BrightnessKeyTarget(
            displayID: id, identity: "\(generation.uuidString)|\(state.hardware.uuid ?? state.hardware.signature)",
            isBuiltin: state.hardware.isBuiltin, usesExtendedBrightness: state.hdrBoostEnabled,
            canControl: acceptsInput && state.canControl && !state.isChangingMode
        )
    }

    func step(_ direction: BrightnessDirection, fine: Bool, target: BrightnessKeyTarget) {
        guard let current = keyboardTarget(for: target.displayID), current.identity == target.identity,
              current.canControl else { return }
        step(direction, fine: fine, for: target.displayID)
    }

    var automaticBrightnessDisplays: [AutoBrightnessDisplay] {
        guard acceptsInput else { return [] }
        return devices.values.compactMap { state in
            guard let identity = state.hardware.uuid else { return nil }
            return AutoBrightnessDisplay(
                id: state.hardware.id, identity: identity, isBuiltin: state.hardware.isBuiltin,
                level: state.level, maximum: state.maximumLevel,
                canControl: state.hardware.isBuiltin
                    ? state.hardware.canControl && state.hardware.isActive && !state.needsHDRRecovery
                    : state.canControl,
                isBusy: state.isWriting || state.isChangingMode
            )
        }
    }

    func adoptNativeBrightness(_ value: Double, for id: UInt32) {
        guard acceptsInput, value.isFinite, var state = devices[id], state.hardware.isBuiltin,
              !state.isWriting, !state.isChangingMode, !state.needsHDRRecovery,
              let previous = state.confirmed,
              let raw = try? previous.rawValue(for: value),
              let reading = try? DDCBrightnessReading(current: raw, maximum: previous.maximum) else { return }
        state.confirmed = reading
        if !state.hdrBoostEnabled && !state.hasSoftwareOutput {
            let logical = previous == reading ? state.confirmedLevel
                : BrightnessPipeline.logicalLevel(hardware: reading.normalized, preferences: state.preferences)
            state.level = logical
            state.confirmedLevel = logical
        }
        devices[id] = state
    }

    // MARK: - Shutdown and restoration

    func prepareForTermination() {
        _ = beginShutdown()
        _ = effects.restoreAll()
    }

    func terminateRestoringEffects() async {
        let work = beginShutdown()
        for task in work { await task.value }
        _ = await effects.restoreAllAndWait()
    }

    private func beginShutdown() -> [Task<Void, Never>] {
        guard !isShuttingDown else { return [] }
        isShuttingDown = true
        isLoading = true
        onTopologyChanging?()
        generation = UUID()
        heartbeat?.cancel()
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        if let wakeObserver { NSWorkspace.shared.notificationCenter.removeObserver(wakeObserver) }
        screenObserver = nil
        wakeObserver = nil
        let work = Array(writers.values) + Array(modeTasks.values)
        for task in work { task.cancel() }
        pending.removeAll()
        osd.hide()
        return work
    }
}
