import Foundation
import Testing
@testable import BrightenUI

@MainActor
struct AutoBrightnessServiceTests {
    @Test func desktopsHaveNoSourceNoPollingAndNoOutput() async throws {
        let fixture = try AutoFixture()
        defer { fixture.close() }
        fixture.displays = [fixture.external(level: 0.6)]
        fixture.service.reconcile()
        #expect(!fixture.service.hasBuiltin)
        #expect(fixture.source.observed.isEmpty)
        #expect(fixture.applied.isEmpty)
    }

    @Test func anUnreadableBuiltinDoesNotExposeAnAutomaticControl() throws {
        let fixture = try AutoFixture()
        defer { fixture.close() }
        fixture.displays = [fixture.builtin(canControl: false), fixture.external(level: 0.6)]
        fixture.service.reconcile()
        #expect(!fixture.service.hasBuiltin)
        #expect(fixture.source.observed.isEmpty)
    }

    @Test func startupAndReconnectPinOffsetsWithoutChangingBrightness() throws {
        let fixture = try AutoFixture()
        defer { fixture.close() }
        fixture.displays = [fixture.builtin(), fixture.external(level: 0.6)]
        fixture.service.reconcile()
        fixture.source.emit(0.5)
        #expect(fixture.applied.isEmpty)
        fixture.source.emit(0.6)
        #expect(abs((fixture.applied.last?.1 ?? 0) - 0.7) < 0.000001)
        fixture.applied.removeAll()
        let oldCallback = fixture.source.change
        fixture.displays = [fixture.external(level: 0.7)]
        fixture.service.reconcile()
        oldCallback?(0.9)
        #expect(fixture.applied.isEmpty)
        fixture.displays = [fixture.builtin(), fixture.external(level: 0.7)]
        fixture.service.reconcile()
        fixture.source.emit(0.4)
        #expect(fixture.applied.isEmpty)
        fixture.source.emit(0.5)
        #expect(abs((fixture.applied.last?.1 ?? 0) - 0.8) < 0.000001)
    }

    @Test func zeroIsAValidNativeBrightnessAndUnavailableHoldsTheExternal() throws {
        let fixture = try AutoFixture()
        defer { fixture.close() }
        fixture.displays = [fixture.builtin(), fixture.external(level: 0.6)]
        fixture.service.reconcile()
        fixture.source.emit(0.5)
        fixture.source.emit(0)
        #expect(abs((fixture.applied.last?.1 ?? 0) - 0.1) < 0.000001)
        let count = fixture.applied.count
        fixture.source.emit(nil)
        #expect(fixture.service.isPaused)
        #expect(fixture.applied.count == count)
        fixture.source.emit(0.8)
        #expect(fixture.applied.count == count)
    }

    @Test func manualKeysAndExternalAdjustmentsRebaseWithoutCrossDisplayWrites() async throws {
        let fixture = try AutoFixture()
        defer { fixture.close() }
        fixture.displays = [fixture.builtin(), fixture.external(level: 0.6)]
        fixture.service.reconcile()
        fixture.source.emit(0.5)
        fixture.service.nativeKeyActivity(true)
        fixture.source.emit(0.7)
        #expect(fixture.applied.isEmpty)
        fixture.service.nativeKeyActivity(false)
        await fixture.service.finishManualGesture()
        fixture.source.emit(0.7)
        fixture.displays = [fixture.builtin(), fixture.external(level: 0.8)]
        fixture.service.manualAdjustment(displayID: 2)
        fixture.source.emit(0.8)
        #expect(abs((fixture.applied.last?.1 ?? 0) - 0.9) < 0.000001)
    }

    @Test func aDelayedFallbackReadOfAManualKeyDoesNotMoveFollowers() async throws {
        let fixture = try AutoFixture()
        defer { fixture.close() }
        fixture.displays = [fixture.builtin(), fixture.external(level: 0.6)]
        fixture.service.reconcile()
        fixture.source.emit(0.5)
        fixture.service.nativeKeyActivity(true)
        fixture.service.nativeKeyActivity(false)
        await fixture.service.finishManualGesture()
        fixture.source.emit(0.6)
        #expect(fixture.applied.isEmpty)
        fixture.source.emit(0.7)
        #expect(abs((fixture.applied.last?.1 ?? 0) - 0.7) < 0.000001)
    }

    @Test func aBusyManualSourceKeepsRebaseliningUntilTheWriteFinishes() async throws {
        let fixture = try AutoFixture()
        defer { fixture.close() }
        fixture.displays = [fixture.builtin(), fixture.external(level: 0.6)]
        fixture.service.reconcile()
        fixture.source.emit(0.5)
        fixture.service.nativeKeyActivity(true)
        fixture.service.nativeKeyActivity(false)
        await fixture.service.finishManualGesture()
        fixture.displays = [fixture.builtin(isBusy: true), fixture.external(level: 0.6)]
        fixture.source.emit(0.5)
        fixture.displays = [fixture.builtin(), fixture.external(level: 0.6)]
        fixture.source.emit(0.7)
        #expect(fixture.applied.isEmpty)
        fixture.source.emit(0.8)
        #expect(abs((fixture.applied.last?.1 ?? 0) - 0.7) < 0.000001)
    }

    @Test func explicitDisablePersistsAndStopNeverResurrectsObservation() throws {
        let fixture = try AutoFixture()
        defer { fixture.close() }
        fixture.displays = [fixture.builtin(), fixture.external(level: 0.6)]
        fixture.service.reconcile()
        fixture.service.isEnabled = false
        #expect(fixture.source.stops > 0)
        #expect(fixture.defaults.object(forKey: "brightness.auto.enabled") as? Bool == false)
        let before = fixture.source.observed.count
        fixture.service.stop()
        fixture.service.isEnabled = true
        fixture.service.reconcile()
        #expect(fixture.source.observed.count == before)
    }

    @Test func enablingDoesNotReportFailureWhileTheFirstSourceReadingIsPending() throws {
        let fixture = try AutoFixture()
        defer { fixture.close() }
        fixture.defaults.set(false, forKey: "brightness.auto.enabled")
        fixture.displays = [fixture.builtin(), fixture.external(level: 0.6)]
        fixture.service.reconcile()

        fixture.service.isEnabled = true
        #expect(fixture.service.hasBuiltin)
        #expect(!fixture.service.isSourceUnavailable)
        fixture.source.emit(0)
        #expect(!fixture.service.isSourceUnavailable)
        #expect(fixture.applied.isEmpty)
    }

    @Test func onlyAFailedReadingShowsUnavailableAndReconnectingClearsTheOldFailure() throws {
        let fixture = try AutoFixture()
        defer { fixture.close() }
        fixture.displays = [fixture.builtin(), fixture.external(level: 0.6)]
        fixture.service.reconcile()
        fixture.source.emit(nil)
        #expect(fixture.service.isSourceUnavailable)

        fixture.service.suspend()
        #expect(!fixture.service.isSourceUnavailable)
        fixture.service.reconcile()
        #expect(!fixture.service.isSourceUnavailable)
        fixture.source.emit(0.5)
        #expect(!fixture.service.isSourceUnavailable)
        #expect(fixture.applied.isEmpty)
    }
}

@MainActor
private final class AutoFixture {
    let source = AutoSourceFixture()
    let defaults: UserDefaults
    let suite = "org.damon233.brighten.auto-tests.\(UUID())"
    var displays: [AutoBrightnessDisplay] = []
    var applied: [(UInt32, Double)] = []
    lazy var service = AutoBrightnessService(defaults: defaults, source: source,
        displays: { [weak self] in self?.displays ?? [] },
        apply: { [weak self] id, level in self?.applied.append((id, level)) },
        nativeRead: { _, _ in }, automaticallyPoll: false)
    init() throws { defaults = try #require(UserDefaults(suiteName: suite)) }
    func builtin(canControl: Bool = true, isBusy: Bool = false) -> AutoBrightnessDisplay {
        .init(id: 1, identity: "builtin", isBuiltin: true, level: 0.5, maximum: 1, canControl: canControl, isBusy: isBusy)
    }
    func external(level: Double) -> AutoBrightnessDisplay {
        .init(id: 2, identity: "external", isBuiltin: false, level: level, maximum: 1, canControl: true, isBusy: false)
    }
    func close() { service.stop(); defaults.removePersistentDomain(forName: suite) }
}

@MainActor
private final class AutoSourceFixture: AutoBrightnessMonitoring {
    var observed: [UInt32] = []
    var change: (@MainActor @Sendable (Double?) -> Void)?
    var stops = 0
    func observe(displayID: UInt32, identity: String, change: @escaping @MainActor @Sendable (Double?) -> Void) {
        observed.append(displayID); self.change = change
    }
    func poll() async {}
    func stop() { stops += 1; change = nil }
    func emit(_ level: Double?) { change?(level) }
}
