import Foundation
import Testing
import BrightenCore
@testable import BrightenUI

@MainActor
private final class BrightnessKeyTestCancellation: BrightnessKeyCancellation {
    var cancelled = false
    func cancel() { cancelled = true }
}

@MainActor
private final class BrightnessKeyTestTap: BrightnessKeyTap {
    var isEnabled = true
    var cancelled = false
    func cancel() { cancelled = true; isEnabled = false }
}

@MainActor
private final class BrightnessKeyTestWeakReference {
    weak var value: BrightnessKeyService?
    init(_ value: BrightnessKeyService?) { self.value = value }
}

@MainActor
private final class BrightnessKeyTestEnvironment {
    var trusted = true
    var clock = 10.0
    var prompts = 0
    var installs = 0
    var allowInstall = true
    var observers: [BrightnessKeyTestCancellation] = []
    var tap: BrightnessKeyTestTap?
    var queued: [@MainActor () -> Void] = []
    var timers: [(TimeInterval, BrightnessKeyTestCancellation, @MainActor () -> Void)] = []
    var disabled: (@MainActor () -> Void)?
    var resumed: (@MainActor () -> Void)?
    var target = BrightnessKeyTarget(displayID: 1, identity: "external-1", isBuiltin: false,
                                     usesExtendedBrightness: false, canControl: true)
    var steps: [(BrightnessKeyTarget, BrightnessDirection, Bool)] = []
    var nativeActivity: [Bool] = []
    let defaults: UserDefaults
    let suite = "BrightnessKeyServiceTests.\(UUID().uuidString)"

    init() { defaults = UserDefaults(suiteName: suite)! }

    func makeService() -> BrightnessKeyService {
        let dependencies = BrightnessKeyDependencies(
            isTrusted: { self.trusted }, requestTrust: { self.prompts += 1 },
            makeTap: { _, disabled in
                self.installs += 1
                guard self.allowInstall else { return nil }
                self.disabled = disabled
                let tap = BrightnessKeyTestTap()
                self.tap = tap
                return tap
            },
            schedule: { interval, action in
                let cancellation = BrightnessKeyTestCancellation()
                self.timers.append((interval, cancellation, action))
                return cancellation
            },
            observeResume: { action in
                self.resumed = action
                let cancellation = BrightnessKeyTestCancellation()
                self.observers.append(cancellation)
                return cancellation
            },
            enqueue: { self.queued.append($0) }, now: { self.clock }
        )
        return BrightnessKeyService(target: { self.target },
                                    step: { self.steps.append(($0, $1, $2)) },
                                    nativeKeyActivity: { self.nativeActivity.append($0) },
                                    defaults: defaults, dependencies: dependencies)
    }

    func drain() { while !queued.isEmpty { queued.removeFirst()() } }
    func fireTimer(interval: TimeInterval) {
        for timer in timers where timer.0 == interval && !timer.1.cancelled { timer.2() }
    }
    func cleanup(_ service: BrightnessKeyService) { service.stop(); defaults.removePersistentDomain(forName: suite) }
}

@MainActor
struct BrightnessKeyServiceTests {
    private func raw(_ key: Int64 = 144, up: Bool = false, repeat repeating: Bool = false,
                     time: UInt64 = 1_000_000_000,
                     modifiers: BrightnessKeyEvent.Modifiers = []) throws -> BrightnessKeyEvent {
        try #require(BrightnessKeyEvent.decode(rawType: up ? 11 : 10, keyCode: key,
                                               modifiers: modifiers, isRepeat: repeating, timestamp: time))
    }

    private func media(up: Bool = false, repeat repeating: Bool = false,
                       time: UInt64 = 1_000_000_000) throws -> BrightnessKeyEvent {
        try #require(BrightnessKeyEvent.decode(rawType: 14, subtype: 8,
                                               data1: up ? 0x00020b00 : (repeating ? 0x00020a01 : 0x00020a00),
                                               timestamp: time))
    }

    @Test func handledPressDefersExactlyOneStepAndConsumesPairedRelease() throws {
        let environment = BrightnessKeyTestEnvironment()
        let service = environment.makeService()
        defer { environment.cleanup(service) }
        service.start()
        #expect(service.handle(try raw(modifiers: [.option, .shift])))
        #expect(environment.steps.isEmpty)
        environment.drain()
        #expect(environment.steps.count == 1)
        #expect(environment.steps.first?.0.identity == "external-1")
        #expect(environment.steps.first?.1 == .up)
        #expect(environment.steps.first?.2 == true)
        environment.target = .init(displayID: 2, identity: "other", isBuiltin: true,
                                   usesExtendedBrightness: false, canControl: true)
        #expect(service.handle(try raw(up: true)))
        environment.drain()
        #expect(environment.steps.count == 1)
    }

    @Test func nativeBuiltinSDRPassesAndReportsGestureButFunctionAndEDRAreHandled() throws {
        let environment = BrightnessKeyTestEnvironment()
        environment.target = .init(displayID: 2, identity: "builtin", isBuiltin: true,
                                   usesExtendedBrightness: false, canControl: true)
        let service = environment.makeService()
        defer { environment.cleanup(service) }
        service.start()
        #expect(!service.handle(try media()))
        #expect(!service.handle(try media(repeat: true, time: 2_000_000_000)))
        #expect(!service.handle(try media(up: true, time: 3_000_000_000)))
        environment.drain()
        #expect(environment.steps.isEmpty)
        #expect(environment.nativeActivity == [true, true, false])
        #expect(service.handle(try raw(120)))
        #expect(service.handle(try raw(120, up: true)))
        environment.target = .init(displayID: 2, identity: "builtin", isBuiltin: true,
                                   usesExtendedBrightness: true, canControl: true)
        #expect(service.handle(try media(time: 4_000_000_000)))
        environment.drain()
        #expect(environment.steps.count == 2)
    }

    @Test func heldRepeatsKeepOriginalTargetAndNativeRouteDespitePointerMovement() throws {
        let environment = BrightnessKeyTestEnvironment()
        let service = environment.makeService()
        defer { environment.cleanup(service) }
        service.start()
        #expect(service.handle(try raw()))
        environment.target = .init(displayID: 2, identity: "external-2", isBuiltin: false,
                                   usesExtendedBrightness: false, canControl: true)
        #expect(service.handle(try raw(repeat: true, time: 2_000_000_000)))
        #expect(service.handle(try raw(up: true, time: 3_000_000_000)))
        #expect(service.handle(try raw(time: 4_000_000_000)))
        environment.drain()
        #expect(environment.steps.map { $0.0.identity } == ["external-1", "external-1", "external-2"])
    }

    @Test func rawSystemTwinsAreDeduplicatedWithoutDroppingSamePathRapidPressesOrRepeats() throws {
        let environment = BrightnessKeyTestEnvironment()
        let service = environment.makeService()
        defer { environment.cleanup(service) }
        service.start()
        #expect(service.handle(try raw()))
        #expect(service.handle(try media()))
        #expect(service.handle(try raw(repeat: true, time: 1_001_000_000)))
        #expect(service.handle(try media(repeat: true, time: 1_001_000_000)))
        #expect(service.handle(try raw(repeat: true, time: 1_001_000_000)))
        #expect(service.handle(try raw(up: true, time: 1_002_000_000)))
        #expect(service.handle(try media(up: true, time: 1_002_000_000)))
        #expect(service.handle(try raw(time: 1_003_000_000)))
        environment.drain()
        #expect(environment.steps.count == 4)
    }

    @Test func shortcutsAndUncontrollableTargetsPassForTheEntirePress() throws {
        let environment = BrightnessKeyTestEnvironment()
        let service = environment.makeService()
        defer { environment.cleanup(service) }
        service.start()
        #expect(!service.handle(try raw(modifiers: .option)))
        #expect(!service.handle(try raw(up: true)))
        environment.target = .init(displayID: 1, identity: "loading", isBuiltin: false,
                                   usesExtendedBrightness: false, canControl: false)
        #expect(!service.handle(try raw(time: 2_000_000_000)))
        environment.target = .init(displayID: 1, identity: "ready", isBuiltin: false,
                                   usesExtendedBrightness: false, canControl: true)
        #expect(!service.handle(try raw(repeat: true, time: 3_000_000_000)))
        #expect(!service.handle(try raw(up: true, time: 4_000_000_000)))
        environment.drain()
        #expect(environment.steps.isEmpty)
    }

    @Test func disablingAndTerminalStopCancelRetriesAndQueuedStepsUntilExplicitStart() throws {
        let environment = BrightnessKeyTestEnvironment()
        let service = environment.makeService()
        defer { environment.cleanup(service) }
        service.start()
        #expect(service.handle(try raw()))
        service.isEnabled = false
        environment.drain()
        environment.fireTimer(interval: 0.5)
        environment.resumed?()
        #expect(!service.isActive)
        #expect(environment.steps.isEmpty)
        #expect(environment.installs == 1)
        #expect(environment.tap?.cancelled == true)
        #expect(environment.observers.allSatisfy { $0.cancelled })
        service.stop()
        service.isEnabled = true
        environment.resumed?()
        #expect(environment.installs == 1)
        service.start()
        #expect(environment.installs == 2)
        #expect(service.isActive)
    }

    @Test func missingTrustNeverPromptsAndGrantRetriesStopAfterDisable() {
        let environment = BrightnessKeyTestEnvironment()
        environment.trusted = false
        let service = environment.makeService()
        defer { environment.cleanup(service) }
        service.start()
        #expect(service.needsPermission)
        #expect(!service.isActive)
        #expect(environment.prompts == 0)
        #expect(environment.installs == 0)
        service.requestPermission()
        #expect(environment.prompts == 1)
        environment.trusted = true
        environment.fireTimer(interval: 2)
        #expect(service.isActive)
        #expect(!service.needsPermission)
        service.isEnabled = false
        environment.fireTimer(interval: 2)
        environment.resumed?()
        #expect(environment.installs == 1)
    }

    @Test func systemDisableAndWatchdogWaitThreeSecondsBeforeReinstalling() {
        let environment = BrightnessKeyTestEnvironment()
        let service = environment.makeService()
        defer { environment.cleanup(service) }
        service.start()
        environment.disabled?()
        environment.drain()
        #expect(!service.isActive)
        #expect(environment.tap?.cancelled == true)
        environment.clock = 12
        environment.fireTimer(interval: 2)
        environment.resumed?()
        #expect(environment.installs == 1)
        environment.clock = 13
        environment.fireTimer(interval: 2)
        #expect(environment.installs == 2)
        environment.trusted = false
        environment.fireTimer(interval: 0.5)
        #expect(!service.isActive)
        #expect(service.needsPermission)
        environment.trusted = true
        environment.clock = 15
        environment.resumed?()
        #expect(environment.installs == 2)
        environment.clock = 16
        environment.resumed?()
        #expect(environment.installs == 3)
    }

    @Test func nativePassthroughHoldCannotMoveOntoAnExternalDisplay() throws {
        let environment = BrightnessKeyTestEnvironment()
        environment.target = .init(displayID: 2, identity: "builtin", isBuiltin: true,
                                   usesExtendedBrightness: false, canControl: true)
        let service = environment.makeService()
        defer { environment.cleanup(service) }
        service.start()
        #expect(!service.handle(try raw()))
        environment.target = .init(displayID: 1, identity: "external", isBuiltin: false,
                                   usesExtendedBrightness: false, canControl: true)
        #expect(!service.handle(try raw(repeat: true, time: 2_000_000_000)))
        #expect(!service.handle(try raw(up: true, time: 3_000_000_000)))
        environment.drain()
        #expect(environment.steps.isEmpty)
        #expect(environment.nativeActivity == [true, true, false])
        #expect(service.handle(try raw(time: 4_000_000_000)))
        environment.drain()
        #expect(environment.steps.map { $0.0.identity } == ["external"])
    }

    @Test func failedInstallationRetriesWithoutPromptingOrCreatingDuplicateActiveTaps() {
        let environment = BrightnessKeyTestEnvironment()
        environment.allowInstall = false
        let service = environment.makeService()
        defer { environment.cleanup(service) }
        service.start()
        #expect(!service.isActive)
        #expect(!service.needsPermission)
        #expect(environment.installs == 1)
        #expect(environment.prompts == 0)
        environment.allowInstall = true
        environment.fireTimer(interval: 2)
        service.start()
        environment.resumed?()
        #expect(service.isActive)
        #expect(environment.installs == 2)
    }

    @Test func enablementPersistsAndEnablingAStartedServiceInstallsWithoutPrompting() {
        let environment = BrightnessKeyTestEnvironment()
        let first = environment.makeService()
        #expect(first.isEnabled)
        first.isEnabled = false
        first.stop()
        let second = environment.makeService()
        defer { environment.cleanup(second) }
        #expect(!second.isEnabled)
        second.start()
        #expect(environment.installs == 0)
        second.isEnabled = true
        #expect(second.isActive)
        #expect(environment.installs == 1)
        #expect(environment.prompts == 0)
    }

    @Test func deallocationReleasesTapObserversAndTimersWithoutRequiringStop() {
        let environment = BrightnessKeyTestEnvironment()
        var service: BrightnessKeyService? = environment.makeService()
        let released = BrightnessKeyTestWeakReference(service)
        service?.start()
        service = nil
        #expect(released.value == nil)
        #expect(environment.tap?.cancelled == true)
        #expect(environment.timers.allSatisfy { $0.1.cancelled })
        #expect(environment.observers.allSatisfy { $0.cancelled })
        environment.defaults.removePersistentDomain(forName: environment.suite)
    }

    @Test func disablingNativeGestureReleasesManualActivityAndDropsLateActions() throws {
        let environment = BrightnessKeyTestEnvironment()
        environment.target = .init(displayID: 2, identity: "builtin", isBuiltin: true,
                                   usesExtendedBrightness: false, canControl: true)
        let service = environment.makeService()
        defer { environment.cleanup(service) }
        service.start()
        #expect(!service.handle(try media()))
        environment.drain()
        #expect(!service.handle(try media(repeat: true, time: 2_000_000_000)))
        service.isEnabled = false
        environment.drain()
        #expect(environment.nativeActivity == [true, false])
    }

}
