import BrightenCore
import Foundation
import Testing
@testable import BrightenUI

@MainActor
struct OSDStyleControllerTests {
    @Test func classicTransportSendsAndHidesThroughARealXPCProxy() async throws {
        let listener = ClassicXPCListener()
        defer { listener.invalidate() }
        let osd = TraditionalOSD(makeConnection: { NSXPCConnection(listenerEndpoint: listener.listener.endpoint) })
        var failures = 0
        let request = try #require(TraditionalOSDRequest(displayID: 42, value: 0.5625))
        osd.show(request) { failures += 1 }
        osd.show(request) { failures += 1 }
        osd.hide(displayID: 42)
        let deadline = ContinuousClock.now.advanced(by: .seconds(3))
        while listener.recorder.hidden.isEmpty, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(listener.recorder.filled == [5625, 5625])
        #expect(listener.recorder.hidden == [42])
        #expect(listener.connectionCount == 1)
        #expect(failures == 0)
    }

    @Test func classicTransportReportsUnavailableServiceWithoutCrashing() async throws {
        let name = "org.damon233.brighten.missing-osd.\(UUID())"
        let osd = TraditionalOSD(makeConnection: { NSXPCConnection(machServiceName: name, options: []) })
        var failures = 0
        osd.show(try #require(TraditionalOSDRequest(displayID: 42, value: 0.5))) { failures += 1 }
        let deadline = ContinuousClock.now.advanced(by: .seconds(3))
        while failures == 0, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(failures == 1)
        osd.hide(displayID: 42)
    }

    @Test func olderSystemUsesNativeClassicAndFallsBackToLegacyOnHelperFailure() throws {
        let fixture = try OSDFixture(supportsLiquidGlass: false)
        defer { fixture.close() }
        fixture.controller.show(value: 0.5, for: 42, previousValue: nil, maximum: 1)
        #expect(fixture.traditional.requests.last?.displayID == 42)
        fixture.traditional.failures.last?()
        #expect(fixture.legacy.values == [0.5])
        #expect(fixture.modern.values.isEmpty)
        #expect(fixture.tahoe.values.isEmpty)
        #expect(fixture.glass.values.isEmpty)
        fixture.controller.update(value: 0.49)
        #expect(fixture.legacy.values == [0.5, 0.49])
        fixture.controller.hide()
        #expect(!fixture.legacy.isVisible)
    }

    @Test func tahoeRoutesReadbackAndSliderChangesAndDismissesOnStyleSwitch() throws {
        let fixture = try OSDFixture()
        defer { fixture.close() }
        var changes: [(UInt32, Double)] = []
        fixture.controller.onLevelChange = { changes.append(($0, $1)) }
        fixture.preferences.appearance = .tahoe
        fixture.controller.show(value: 1.5, for: 42, previousValue: 1.4, maximum: 2)
        #expect(fixture.tahoe.values == [1.5])
        #expect(fixture.tahoe.maximum == 2)
        #expect(fixture.controller.displayID == 42)
        #expect(fixture.controller.isVisible)
        #expect(fixture.modern.values.isEmpty)
        #expect(fixture.glass.values.isEmpty)
        #expect(fixture.legacy.values.isEmpty)
        #expect(fixture.traditional.requests.isEmpty)
        fixture.controller.update(value: 1.49)
        #expect(fixture.tahoe.values == [1.5, 1.49])
        fixture.tahoe.onLevelChange?(42, 1.6)
        #expect(changes.count == 1)
        #expect(changes.first?.0 == 42)
        #expect(changes.first?.1 == 1.6)
        fixture.preferences.appearance = .system
        #expect(!fixture.tahoe.isVisible)
        fixture.controller.show(value: 0.5, for: 17, previousValue: nil, maximum: 1)
        #expect(fixture.modern.values == [0.5])
    }

    @Test func legacyUsesItsOwnRendererAndKeepsReadbackUpdates() throws {
        let fixture = try OSDFixture()
        defer { fixture.close() }
        fixture.preferences.appearance = .legacy
        fixture.controller.show(value: 1.5, for: 42, previousValue: 1.4, maximum: 2)
        #expect(fixture.legacy.values == [1.5])
        #expect(fixture.legacy.displayID == 42)
        #expect(fixture.controller.isVisible)
        #expect(fixture.modern.values.isEmpty)
        #expect(fixture.glass.values.isEmpty)
        #expect(fixture.traditional.requests.isEmpty)
        fixture.controller.update(value: 1.49)
        #expect(fixture.legacy.values == [1.5, 1.49])
        fixture.preferences.appearance = .traditionalGlass
        #expect(!fixture.legacy.isVisible)
        fixture.controller.show(value: 0.6, for: 17, previousValue: nil, maximum: 1)
        #expect(fixture.glass.isVisible)
        #expect(fixture.glass.displayID == 17)
    }

    @Test func traditionalGlassUsesOnlyItsLocalRendererAndKeepsConfirmedUpdates() throws {
        let fixture = try OSDFixture()
        defer { fixture.close() }
        fixture.preferences.appearance = .traditionalGlass
        fixture.controller.show(value: 1.5, for: 42, previousValue: 1.4, maximum: 2)
        #expect(fixture.glass.values == [1.5])
        #expect(fixture.glass.displayID == 42)
        #expect(fixture.controller.displayID == 42)
        #expect(fixture.controller.isVisible)
        #expect(fixture.modern.values.isEmpty)
        #expect(fixture.traditional.requests.isEmpty)
        fixture.controller.update(value: 1.49)
        #expect(fixture.glass.values == [1.5, 1.49])
        fixture.controller.hide()
        #expect(!fixture.glass.isVisible)
    }

    @Test func changingBetweenNativeAndGlassTraditionalCannotLeaveBothVisible() throws {
        let fixture = try OSDFixture()
        defer { fixture.close() }
        fixture.preferences.appearance = .traditionalGlass
        fixture.controller.show(value: 0.5, for: 17, previousValue: nil, maximum: 1)
        fixture.preferences.appearance = .traditional
        #expect(!fixture.glass.isVisible)
        fixture.controller.show(value: 0.6, for: 42, previousValue: nil, maximum: 1)
        let failure = fixture.traditional.failures.last
        fixture.preferences.appearance = .traditionalGlass
        failure?()
        #expect(fixture.modern.values.isEmpty)
        #expect(!fixture.controller.isVisible)
        #expect(fixture.traditional.hidden.contains(42))
    }

    @Test func defaultStyleAndModernSliderCallbacksKeepTheExistingPresentationPath() throws {
        let fixture = try OSDFixture()
        defer { fixture.close() }
        var changes: [Double] = []
        fixture.controller.onLevelChange = { _, value in changes.append(value) }
        fixture.controller.show(value: 0.5, for: 17, previousValue: 0.4, maximum: 1)
        #expect(fixture.modern.values == [0.5])
        #expect(fixture.traditional.requests.isEmpty)
        fixture.modern.onLevelChange?(17, 0.6)
        #expect(changes == [0.6])
    }

    @Test func traditionalStyleUsesOnlyTheNativeHelperOnTheRequestedDisplay() throws {
        let fixture = try OSDFixture()
        defer { fixture.close() }
        fixture.preferences.appearance = .traditional
        fixture.controller.show(value: 1.5, for: 42, previousValue: 1.4, maximum: 2)
        #expect(fixture.modern.values.isEmpty)
        #expect(fixture.traditional.requests.last?.displayID == 42)
        #expect(fixture.traditional.requests.last?.filledChiclets == 7500)
        #expect(fixture.controller.displayID == 42)
        #expect(fixture.controller.isVisible)
    }

    @Test func helperFailureFallsBackToModernUsingTheLatestConfirmedValue() throws {
        let fixture = try OSDFixture()
        defer { fixture.close() }
        fixture.preferences.appearance = .traditional
        fixture.controller.show(value: 0.5, for: 42, previousValue: nil, maximum: 1)
        fixture.clock.value += 0.4
        fixture.controller.update(value: 0.49)
        #expect(fixture.traditional.requests.last?.millisecondsUntilFade == 1000)
        fixture.traditional.failures.last?()
        #expect(fixture.modern.values == [0.49])
        #expect(fixture.modern.displayID == 42)
        #expect(fixture.controller.isVisible)
    }

    @Test func classicReadbackKeepsTheOriginalFadeDeadline() async throws {
        let fixture = try OSDFixture()
        defer { fixture.close() }
        fixture.preferences.appearance = .traditional
        fixture.controller.show(value: 0.5, for: 42, previousValue: nil, maximum: 1)
        fixture.clock.value += 0.4
        fixture.controller.update(value: 0.49)
        #expect(fixture.traditional.requests.last?.filledChiclets == 4900)
        // The helper truncates subsecond holds to zero. A local deadline must
        // end this full-second request at the original presentation deadline.
        #expect(fixture.traditional.requests.last?.millisecondsUntilFade == 1000)
        let deadline = ContinuousClock.now.advanced(by: .seconds(2))
        while !fixture.traditional.hidden.contains(42), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(fixture.traditional.hidden == [42])
        #expect(!fixture.controller.isVisible)
    }

    @Test func releasingShiftBeforeReadbackCannotShortenTheClassicHold() throws {
        let fixture = try OSDFixture()
        defer { fixture.close() }
        fixture.preferences.appearance = .traditional
        fixture.clock.modifierFlags = 0x20000
        fixture.controller.show(value: 0.5, for: 42, previousValue: nil, maximum: 1)
        #expect(fixture.traditional.requests.last?.millisecondsUntilFade == 1000)
        fixture.clock.modifierFlags = 0
        fixture.clock.value += 0.4
        fixture.controller.update(value: 0.49)
        #expect(fixture.traditional.requests.last?.millisecondsUntilFade == 10_000)
        fixture.clock.value += 1
        #expect(fixture.controller.isVisible)
    }

    @Test func queuedClassicDismissalUsesTheRemainingTimeAtTaskStart() async throws {
        let fixture = try OSDFixture()
        defer { fixture.close() }
        fixture.preferences.appearance = .traditional
        fixture.controller.show(value: 0.5, for: 42, previousValue: nil, maximum: 1)
        // Advance before yielding to the main-actor dismissal task, as when
        // main-thread work delays its first execution after show().
        fixture.clock.value += 0.9
        fixture.controller.update(value: 0.49)
        let deadline = ContinuousClock.now.advanced(by: .milliseconds(500))
        while fixture.traditional.hidden.isEmpty, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(fixture.traditional.hidden == [42])
    }

    @Test func aNewClassicPresentationCancelsThePreviousFadeDeadline() async throws {
        let fixture = try OSDFixture()
        defer { fixture.close() }
        fixture.preferences.appearance = .traditional
        fixture.controller.show(value: 0.5, for: 42, previousValue: nil, maximum: 1)
        try await Task.sleep(for: .milliseconds(600))
        fixture.clock.value += 0.6
        fixture.controller.show(value: 0.6, for: 42, previousValue: 0.5, maximum: 1)
        try await Task.sleep(for: .milliseconds(500))
        #expect(fixture.traditional.hidden.isEmpty)
        let deadline = ContinuousClock.now.advanced(by: .seconds(2))
        while !fixture.traditional.hidden.contains(42), ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(fixture.traditional.hidden == [42])
    }

    @Test func aLateFailureCannotResurrectHiddenOSDOrTargetADifferentDisplay() throws {
        let fixture = try OSDFixture()
        defer { fixture.close() }
        fixture.preferences.appearance = .traditional
        fixture.controller.show(value: 0.5, for: 17, previousValue: nil, maximum: 1)
        let oldFailure = fixture.traditional.failures.last
        fixture.controller.show(value: 0.8, for: 42, previousValue: nil, maximum: 1)
        oldFailure?()
        #expect(fixture.modern.values.isEmpty)
        #expect(fixture.controller.displayID == 42)
        let failure = fixture.traditional.failures.last
        fixture.controller.hide()
        failure?()
        #expect(fixture.modern.values.isEmpty)
        #expect(!fixture.controller.isVisible)
        #expect(fixture.controller.displayID == nil)
        #expect(fixture.traditional.hidden.contains(42))
    }

    @Test func styleChangesDismissThePreviousPresentationAndTakeEffectOnTheNextKey() throws {
        let fixture = try OSDFixture()
        defer { fixture.close() }
        fixture.preferences.appearance = .traditional
        fixture.controller.show(value: 0.5, for: 17, previousValue: nil, maximum: 1)
        fixture.preferences.appearance = .system
        #expect(!fixture.controller.isVisible)
        #expect(fixture.traditional.hidden.contains(17))
        fixture.controller.show(value: 0.6, for: 42, previousValue: nil, maximum: 1)
        #expect(fixture.modern.values == [0.6])
        #expect(fixture.traditional.requests.count == 1)
    }

    @Test func invalidRequestsAndReadbackAfterExpiryNeverReachTheHelper() throws {
        let fixture = try OSDFixture()
        defer { fixture.close() }
        fixture.preferences.appearance = .traditional
        fixture.controller.show(value: .nan, for: 42, previousValue: nil, maximum: 1)
        #expect(fixture.traditional.requests.isEmpty)
        #expect(fixture.modern.values.isEmpty)
        fixture.controller.show(value: 0.5, for: 42, previousValue: nil, maximum: 1)
        fixture.clock.value += 2
        fixture.controller.update(value: 0.49)
        #expect(fixture.traditional.requests.count == 1)
        #expect(!fixture.controller.isVisible)
        fixture.traditional.failures.last?()
        #expect(fixture.modern.values.isEmpty)
    }
}

private final class ClassicXPCRecorder: NSObject, OSDUIHelperProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var filledStorage: [UInt32] = []
    private var hiddenStorage: [UInt32] = []
    var filled: [UInt32] { lock.withLock { filledStorage } }
    var hidden: [UInt32] { lock.withLock { hiddenStorage } }

    func showImage(_ image: Int64, onDisplayID displayID: UInt32, priority: UInt32,
                   msecUntilFade: UInt32, filledChiclets: UInt32, totalChiclets: UInt32, locked: Bool) {
        lock.withLock { filledStorage.append(filledChiclets) }
    }
    func fadeClassicImage(onDisplay displayID: UInt32) {
        lock.withLock { hiddenStorage.append(displayID) }
    }
}

private final class ClassicXPCListener: NSObject, NSXPCListenerDelegate, @unchecked Sendable {
    let listener = NSXPCListener.anonymous()
    let recorder = ClassicXPCRecorder()
    private let lock = NSLock()
    private var connections: [NSXPCConnection] = []
    var connectionCount: Int { lock.withLock { connections.count } }

    override init() {
        super.init()
        listener.delegate = self
        listener.resume()
    }

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        connection.exportedInterface = NSXPCInterface(with: OSDUIHelperProtocol.self)
        connection.exportedObject = recorder
        lock.withLock { connections.append(connection) }
        connection.resume()
        return true
    }

    func invalidate() {
        listener.invalidate()
        lock.withLock { connections }.forEach { $0.invalidate() }
    }
}

@MainActor
private final class OSDFixture {
    let modern = ModernOSDFixture()
    let tahoe = ModernOSDFixture()
    let glass = ModernOSDFixture()
    let legacy = ModernOSDFixture()
    let traditional = TraditionalOSDFixture()
    let clock = OSDClock()
    let preferences: OSDAppearancePreferences
    let controller: OSDStyleController
    let defaults: UserDefaults
    let suite = "org.damon233.brighten.osd-routing-tests.\(UUID())"

    init(supportsLiquidGlass: Bool = true) throws {
        defaults = try #require(UserDefaults(suiteName: suite))
        preferences = OSDAppearancePreferences(defaults: defaults, supportsLiquidGlass: supportsLiquidGlass,
            operatingSystemVersion: .init(majorVersion: 27, minorVersion: 2, patchVersion: 0))
        controller = OSDStyleController(preferences: preferences, modern: modern, tahoe: tahoe, glass: glass, legacy: legacy, traditional: traditional,
                                        now: { [clock] in clock.value },
                                        modifierFlags: { [clock] in clock.modifierFlags })
    }
    func close() { controller.hide(); defaults.removePersistentDomain(forName: suite) }
}

@MainActor private final class OSDClock {
    var value = 10.0
    var modifierFlags: UInt = 0
}

@MainActor
private final class ModernOSDFixture: BrightnessOSDProviding {
    var displayID: UInt32?
    var isVisible = false
    var values: [Double] = []
    var maximum = 1.0
    var onLevelChange: (@MainActor (UInt32, Double) -> Void)?
    func show(value: Double, for displayID: UInt32, previousValue: Double?, maximum: Double) {
        self.displayID = displayID; isVisible = true; values.append(value)
        self.maximum = maximum
    }
    func update(value: Double) { values.append(value) }
    func hide() { isVisible = false; displayID = nil }
}

@MainActor
private final class TraditionalOSDFixture: TraditionalOSDDisplaying {
    var requests: [TraditionalOSDRequest] = []
    var failures: [@MainActor @Sendable () -> Void] = []
    var hidden: [UInt32] = []
    func show(_ request: TraditionalOSDRequest, onFailure: @escaping @MainActor @Sendable () -> Void) {
        requests.append(request); failures.append(onFailure)
    }
    func hide(displayID: UInt32) { hidden.append(displayID) }
}
