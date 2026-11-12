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
    @ObservationIgnored private var screenObserver: NSObjectProtocol?

    init(osd: OSDController, displays: DisplayCatalog) {
        self.osd = osd
        self.displays = displays
        osd.onLevelChange = { [weak self] id, level in self?.setBrightness(level, for: id) }
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in await self?.refresh() }
        }
        Task { [weak self] in await self?.refresh() }
    }

    func refresh() async {
        generation = UUID()
        let current = generation
        for writer in writers.values { writer.cancel() }
        writers.removeAll()
        pending.removeAll()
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

    func showOSD(for id: UInt32) {
        guard !isLoading, let state = devices[id], state.canControl,
              let screen = displays.screen(for: id) else { return }
        osd.show(value: state.level, on: screen)
    }
}
