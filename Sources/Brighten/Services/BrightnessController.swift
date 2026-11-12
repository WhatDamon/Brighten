import AppKit
import BrightenCore
import BrightenHardware
import Observation

struct DisplayBrightnessState {
    let hardware: HardwareDisplay
    var confirmed: DDCBrightnessReading?
    var level: Double
    var isWriting = false
    var error: String?

    var canControl: Bool { hardware.canControl }
}

@MainActor
@Observable
final class BrightnessController {
    private(set) var devices: [UInt32: DisplayBrightnessState] = [:]
    private(set) var isLoading = true
    @ObservationIgnored private let hardware = DisplayHardware()
    @ObservationIgnored private let osd: OSDController
    @ObservationIgnored private let displays: DisplayCatalog
    @ObservationIgnored private var generation = UUID()
    @ObservationIgnored private var pending: [UInt32: Double] = [:]
    @ObservationIgnored private var writers: [UInt32: Task<Void, Never>] = [:]
    @ObservationIgnored private var requestRevisions: [UInt32: UInt64] = [:]
    @ObservationIgnored private var readingTokens: [UInt32: BrightnessReadToken] = [:]
    @ObservationIgnored private var screenObserver: NSObjectProtocol?
    @ObservationIgnored private var wakeObserver: NSObjectProtocol?

    init(osd: OSDController, displays: DisplayCatalog) {
        self.osd = osd
        self.displays = displays
        osd.onLevelChange = { [weak self] id, level in self?.setBrightness(level, for: id) }
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in await self?.refresh() }
        }
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in await self?.synchronizeReadings() }
        }
        Task { [weak self] in await self?.refresh() }
    }

    func refresh() async {
        generation = UUID()
        let current = generation
        for writer in writers.values { writer.cancel() }
        writers.removeAll()
        pending.removeAll()
        requestRevisions.removeAll()
        readingTokens.removeAll()
        isLoading = true
        osd.hide()
        let connected = await hardware.scan()
        guard current == generation else { return }
        devices = Dictionary(uniqueKeysWithValues: connected.map {
            ($0.id, DisplayBrightnessState(
                hardware: $0, confirmed: $0.reading,
                level: $0.reading?.normalized ?? 0, error: $0.error
            ))
        })
        isLoading = false
    }

    func setBrightness(_ requested: Double, for id: UInt32) {
        guard !isLoading, var state = devices[id], state.canControl,
              let range = state.confirmed, let level = BrightnessLevel(requested),
              let rawValue = try? range.rawValue(for: level.value),
              let oldRawValue = try? range.rawValue(for: state.level),
              let screen = displays.screen(for: id) else { return }
        let hadError = state.error != nil
        requestRevisions[id, default: 0] &+= 1
        let previous = state.level
        state.level = Double(rawValue) / Double(range.maximum)
        state.error = nil
        devices[id] = state
        osd.show(value: requested > 1 ? requested : state.level, on: screen, previousValue: previous)
        guard rawValue != oldRawValue || hadError else { return }
        pending[id] = state.level
        devices[id]?.isWriting = true
        guard writers[id] == nil else { return }

        let current = generation
        writers[id] = Task { [weak self] in
            guard let self else { return }
            defer {
                if self.generation == current {
                    self.writers[id] = nil
                    self.devices[id]?.isWriting = false
                }
            }
            do { try await Task.sleep(for: .milliseconds(35)) }
            catch { return }
            while !Task.isCancelled, self.generation == current,
                  let target = self.pending.removeValue(forKey: id) {
                do {
                    let confirmed = try await self.hardware.write(displayID: id, level: target)
                    guard !Task.isCancelled, self.generation == current else { return }
                    self.devices[id]?.confirmed = confirmed
                    self.devices[id]?.error = nil
                    if self.pending[id] == nil {
                        self.devices[id]?.level = confirmed.normalized
                        if self.osd.displayID == id, self.osd.presentation.isVisible {
                            self.osd.update(value: confirmed.normalized)
                        }
                    }
                } catch {
                    guard !Task.isCancelled, self.generation == current else { return }
                    self.devices[id]?.error = error.localizedDescription
                    if self.pending[id] == nil {
                        self.devices[id]?.level = self.devices[id]?.confirmed?.normalized ?? 0
                        if self.osd.displayID == id { self.osd.hide() }
                    }
                }
            }
        }
    }

    func step(_ direction: BrightnessDirection, fine: Bool = false, for id: UInt32) {
        guard let state = devices[id], let range = state.confirmed,
              let target = BrightnessSteps.next(
                from: state.level, direction: direction, fine: fine, maximum: range.maximum
              ) else { return }
        setBrightness(target, for: id)
    }

    /// Updates cached levels without re-enumerating services or setting brightness.
    func synchronizeReadings() async {
        guard !isLoading else { return }
        let topology = generation
        let ids = Array(devices.keys)
        for id in ids {
            guard generation == topology, !Task.isCancelled else { return }
            guard devices[id]?.canControl == true,
                  writers[id] == nil, pending[id] == nil, readingTokens[id] == nil else { continue }
            let token = readToken(for: id)
            readingTokens[id] = token
            do {
                let value = try await hardware.read(displayID: id)
                if !Task.isCancelled, token.canAdopt(
                    current: readToken(for: id),
                    hasOutstandingWrite: writers[id] != nil || pending[id] != nil
                ) {
                    devices[id]?.confirmed = value
                    devices[id]?.level = value.normalized
                    devices[id]?.error = nil
                    if osd.displayID == id, osd.presentation.isVisible { osd.update(value: value.normalized) }
                }
            } catch is CancellationError {
                // SwiftUI cancels panel/menu tasks when they close. This is not
                // a hardware failure; retain the last confirmed display state.
            } catch {
                if !Task.isCancelled, token.canAdopt(
                    current: readToken(for: id),
                    hasOutstandingWrite: writers[id] != nil || pending[id] != nil
                ) { devices[id]?.error = error.localizedDescription }
            }
            if readingTokens[id] == token { readingTokens[id] = nil }
        }
    }

    private func readToken(for id: UInt32) -> BrightnessReadToken {
        BrightnessReadToken(topology: generation, request: requestRevisions[id, default: 0])
    }

    func showOSD(for id: UInt32) {
        guard !isLoading, let state = devices[id], state.canControl,
              let screen = displays.screen(for: id) else { return }
        osd.show(value: state.level, on: screen)
    }
}
