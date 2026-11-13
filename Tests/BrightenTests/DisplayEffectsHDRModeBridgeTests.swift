import Foundation
import Testing
@testable import BrightenUI

@MainActor
private final class DisplayEffectsHDRState {
    var enabled = false
    var ignoreDisable = false
    var writes: [Bool] = []
    var enableSnapshotsBeforeSettling = 0
    var enablePending = false
}

@MainActor
private final class DisplayEffectsFakeMPDisplay: NSObject {
    let state: DisplayEffectsHDRState
    private var snapshot: Bool
    init(state: DisplayEffectsHDRState) {
        self.state = state
        if state.enablePending {
            if state.enableSnapshotsBeforeSettling == 0 {
                state.enabled = true
                state.enablePending = false
            } else {
                state.enableSnapshotsBeforeSettling -= 1
            }
        }
        self.snapshot = state.enabled
    }
    @objc var hasHDRModes: Bool { true }
    @objc var preferHDRModes: Bool { snapshot }
    @objc func setPreferHDRModes(_ enabled: Bool) {
        state.writes.append(enabled)
        // Model a local preference object accepting the setter even when the
        // system rejects the change. Only a fresh object reveals actual state.
        snapshot = enabled
        if enabled, state.enableSnapshotsBeforeSettling > 0 {
            state.enablePending = true
        } else if enabled || !state.ignoreDisable { state.enabled = enabled }
    }
}

@MainActor
struct DisplayEffectsHDRModeBridgeTests {
    private func bridge(_ state: DisplayEffectsHDRState) -> HDRModeBridge {
        HDRModeBridge(displayProvider: { _ in DisplayEffectsFakeMPDisplay(state: state) },
                      uuidProvider: { _ in "test-display" },
                      potentialProvider: { _ in 2 }, builtinProvider: { _ in false })
    }

    @Test func rejectedRestoreRetainsOwnershipUntilFreshPreferenceConfirmsIt() async throws {
        let state = DisplayEffectsHDRState()
        let bridge = bridge(state)
        try await bridge.enable(for: 1, isBuiltin: false)
        state.ignoreDisable = true
        await #expect(throws: (any Error).self) { try await bridge.restoreAndWait(for: 1) }
        #expect(bridge.ownedDisplayIDs.contains(1))
        #expect(bridge.mode(for: 1) == true)
        state.ignoreDisable = false
        try await bridge.restoreAndWait(for: 1)
        #expect(!bridge.ownedDisplayIDs.contains(1))
        #expect(state.writes == [true, false, false])
        #expect(bridge.mode(for: 1) == false)
    }

    @Test func synchronousQuitRestoreDoesNotForgetAnUnconfirmedRequest() async throws {
        let state = DisplayEffectsHDRState()
        let bridge = bridge(state)
        try await bridge.enable(for: 1, isBuiltin: false)
        state.ignoreDisable = true
        #expect(throws: (any Error).self) { try bridge.restore(for: 1) }
        #expect(bridge.ownedDisplayIDs.contains(1))
        state.ignoreDisable = false
        try bridge.restore(for: 1)
        #expect(!bridge.ownedDisplayIDs.contains(1))
    }

    @Test func cancelledEnableNeverCallsTheModeSetter() async {
        let state = DisplayEffectsHDRState()
        let bridge = bridge(state)
        let request = Task { @MainActor in try await bridge.enable(for: 1, isBuiltin: false) }
        request.cancel()
        await #expect(throws: CancellationError.self) { try await request.value }
        #expect(state.writes.isEmpty)
    }

    @Test func initialSDRReadbackCanSettleBeforeHDRActivationIsConfirmed() async throws {
        let state = DisplayEffectsHDRState()
        state.enableSnapshotsBeforeSettling = 2
        let bridge = bridge(state)
        try await bridge.enable(for: 1, isBuiltin: false)
        #expect(bridge.mode(for: 1) == true)
        #expect(state.writes == [true])
        try await bridge.restoreAndWait(for: 1)
        #expect(bridge.mode(for: 1) == false)
    }

    @Test func failedActivationRetainsTheChangedModeWithoutAnAutomaticRollbackWrite() async throws {
        let state = DisplayEffectsHDRState()
        let bridge = HDRModeBridge(displayProvider: { _ in DisplayEffectsFakeMPDisplay(state: state) },
                                   uuidProvider: { _ in "test-display" },
                                   potentialProvider: { _ in state.enabled ? 1 : 2 },
                                   builtinProvider: { _ in false })
        await #expect(throws: (any Error).self) { try await bridge.enable(for: 1, isBuiltin: false) }
        #expect(state.enabled)
        #expect(state.writes == [true])
        #expect(bridge.ownedDisplayIDs.contains(1))
        // Explicit cleanup is a separate caller decision after checking the
        // calibration chain. The bridge must not make it from the enable catch.
        try await bridge.restoreAndWait(for: 1)
    }
}
