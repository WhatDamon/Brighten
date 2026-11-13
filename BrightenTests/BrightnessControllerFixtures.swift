import AppKit
import BrightenCore
import BrightenHardware
import SwiftUI
import Foundation
import Testing
@testable import BrightenUI

// Shared test doubles for the brightness controller suite. Split out of
// BrightnessControllerTests so each behaviour-focused file can use them
// without the fixture definitions dominating the file.

@MainActor
final class Fixture {
    let hardware = FixtureHardware()
    let effects = FixtureEffects()
    let osd = FixtureOSD()
    let controller: BrightnessController
    private let defaults: UserDefaults
    private let suite = "org.damon233.brighten.controller-tests.\(UUID())"

    init(preferences: BrightnessPreferences = .init()) throws {
        defaults = try #require(UserDefaults(suiteName: suite))
        let store = BrightnessPreferencesStore(defaults: defaults)
        try store.save(preferences, uuid: "fixture-display")
        controller = BrightnessController(osd: osd,
            hardware: hardware, effects: effects, preferencesStore: store, startAutomatically: false)
    }

    func close() {
        controller.prepareForTermination()
        defaults.removePersistentDomain(forName: suite)
    }

    func input(harness: InputKeyHarness, source: InputSourceFixture = .init()) -> BrightnessInputController {
        BrightnessInputController(brightness: controller, displays: DisplayCatalog(), defaults: defaults,
            source: source, keyboardDependencies: harness.dependencies, pointer: { 999 }, automaticallyPoll: false)
    }
}

enum FixtureError: Error { case timeout, failedWrite }

@MainActor
final class FixtureOSD: BrightnessOSDProviding {
    var displayID: UInt32?
    var isVisible = false
    var onLevelChange: (@MainActor (UInt32, Double) -> Void)?
    var shownValues: [Double] = []
    var updatedValues: [Double] = []

    func show(value: Double, for displayID: UInt32, previousValue: Double?, maximum: Double) {
        self.displayID = displayID
        isVisible = true
        shownValues.append(value)
    }
    func update(value: Double) { updatedValues.append(value) }
    func hide() { isVisible = false; displayID = nil }
}

actor FixtureHardware: BrightnessHardwareProviding {
    private var current: UInt16 = 100
    private var shouldBlock = false
    private var shouldFail = false
    private var gate: CheckedContinuation<Void, Never>?
    private var writes: [UInt16] = []
    private var available = true
    private var failAfterChanging = false
    private var blockRead = false
    private var readGate: CheckedContinuation<Void, Never>?
    private var builtin = false

    func scan() -> [HardwareDisplay] {
        [HardwareDisplay(id: 999, name: "Fixture", uuid: "fixture-display", isBuiltin: builtin,
                         signature: "fixture", backend: available ? (builtin ? .apple : .ddc) : .unavailable,
                         reading: available ? try? DDCBrightnessReading(current: current, maximum: 100) : nil, error: nil)]
    }
    func read(displayID: UInt32) async throws -> DDCBrightnessReading {
        if blockRead {
            blockRead = false
            await withCheckedContinuation { readGate = $0 }
            throw FixtureError.failedWrite
        }
        return try DDCBrightnessReading(current: current, maximum: 100)
    }
    func write(displayID: UInt32, level: Double) async throws -> DDCBrightnessReading {
        if shouldBlock {
            shouldBlock = false
            await withCheckedContinuation { gate = $0 }
        }
        if shouldFail { shouldFail = false; throw FixtureError.failedWrite }
        if failAfterChanging {
            failAfterChanging = false
            current = UInt16((level * 100).rounded()) - 1
            throw DDCError.verificationFailed(expected: current + 1, actual: current)
        }
        current = UInt16((level * 100).rounded())
        writes.append(current)
        return try DDCBrightnessReading(current: current, maximum: 100)
    }
    func blockNextWrite() { shouldBlock = true }
    func setUnavailable() { available = false }
    func setCurrent(_ value: UInt16) { current = value }
    func setBuiltin() { builtin = true }
    func failNextWrite() { shouldFail = true }
    func failAfterChangingNextWrite() { failAfterChanging = true }
    func blockAndFailNextRead() { blockRead = true }
    func releaseRead() { readGate?.resume(); readGate = nil }
    func waitForSuspendedRead() async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(3))
        while readGate == nil {
            guard ContinuousClock.now < deadline else { throw FixtureError.timeout }
            try await Task.sleep(for: .milliseconds(2))
        }
    }
    func releaseWrite() { gate?.resume(); gate = nil }
    func lastWrittenRaw() -> UInt16? { writes.last }
    func writtenValues() -> [UInt16] { writes }
    func waitForSuspendedWrite() async throws {
        let deadline = ContinuousClock.now.advanced(by: .seconds(3))
        while gate == nil {
            guard ContinuousClock.now < deadline else { throw FixtureError.timeout }
            try await Task.sleep(for: .milliseconds(2))
        }
    }
}

@MainActor
final class FixtureEffects: BrightnessEffectsProviding {
    var applied: [(Double?, Double?, Double?)] = []
    var enableCount = 0
    var failNextApply = false
    var failNextDisable = false
    var failNextEnable = false
    /// Simulates the private framework lookup failing, independently of what the
    /// disable path actually managed to restore.
    var modeUnreadable = false
    var mode: Bool? = false
    var shouldBlockRestoration = false
    var restorationGate: CheckedContinuation<Void, Never>?
    func hdrCapability(for displayID: UInt32, isBuiltin: Bool) -> DisplayHDRCapability {
        .init(canBoost: true, requiresModeSwitch: true, reason: nil)
    }
    func enableHDR(for displayID: UInt32, isBuiltin: Bool) async throws {
        enableCount += 1
        if failNextEnable { failNextEnable = false; throw FixtureError.failedWrite }
        mode = true
    }
    func disableHDR(for displayID: UInt32) async throws {
        if failNextDisable { failNextDisable = false; throw FixtureError.failedWrite }
        mode = false
    }
    func currentHeadroom(for displayID: UInt32) -> Double { 4 }
    func hdrMode(for displayID: UInt32) -> Bool? { modeUnreadable ? nil : mode }
    func apply(displayID: UInt32, gammaFactor: Double?, shadeOpacity: Double?, edrFactor: Double?) throws {
        if failNextApply { failNextApply = false; throw FixtureError.failedWrite }
        applied.append((gammaFactor, shadeOpacity, edrFactor))
    }
    func restore(displayID: UInt32) throws {}
    func restoreAll() -> [String] { [] }
    func restoreAllAndWait() async -> [String] {
        if shouldBlockRestoration {
            shouldBlockRestoration = false
            await withCheckedContinuation { restorationGate = $0 }
        }
        return []
    }
}

@MainActor
final class InputKeyHarness {
    var route: (@MainActor (BrightnessKeyEvent) -> Bool)?
    var queued: [@MainActor () -> Void] = []
    var deferActions = false
    var dependencies: BrightnessKeyDependencies {
        .init(isTrusted: { true }, requestTrust: {},
              makeTap: { [weak self] route, _ in self?.route = route; return InputTapFixture() },
              schedule: { _, _ in InputCancellationFixture() },
              observeResume: { _ in InputCancellationFixture() },
              enqueue: { [weak self] action in
                  if self?.deferActions == true { self?.queued.append(action) } else { action() }
              }, now: { 0 })
    }
}

@MainActor
final class InputTapFixture: BrightnessKeyTap {
    private(set) var isEnabled = true
    func cancel() { isEnabled = false }
}

@MainActor
final class InputCancellationFixture: BrightnessKeyCancellation {
    func cancel() {}
}

@MainActor
final class InputSourceFixture: AutoBrightnessMonitoring {
    var change: (@MainActor @Sendable (Double?) -> Void)?
    func observe(displayID: UInt32, identity: String, change: @escaping @MainActor @Sendable (Double?) -> Void) {
        self.change = change
    }
    func poll() async {}
    func stop() { change = nil }
}
