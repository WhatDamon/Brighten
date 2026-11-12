import AppKit
@preconcurrency import ApplicationServices
import BrightenCore
import CoreGraphics
import Observation

struct BrightnessKeyTarget: Equatable, Sendable {
    let displayID: UInt32
    let identity: String
    let isBuiltin: Bool
    let usesExtendedBrightness: Bool
    let canControl: Bool
}

@MainActor
protocol BrightnessKeyCancellation: AnyObject {
    func cancel()
}

@MainActor
protocol BrightnessKeyTap: BrightnessKeyCancellation {
    var isEnabled: Bool { get }
}

/// All operating-system effects live behind these dependencies. Routing tests never
/// install a tap, request Accessibility, post input, or access a display.
@MainActor
struct BrightnessKeyDependencies {
    var isTrusted: @MainActor () -> Bool
    var requestTrust: @MainActor () -> Void
    var makeTap: @MainActor (
        @escaping @MainActor (BrightnessKeyEvent) -> Bool,
        @escaping @MainActor () -> Void
    ) -> (any BrightnessKeyTap)?
    var schedule: @MainActor (TimeInterval, @escaping @MainActor () -> Void) -> any BrightnessKeyCancellation
    var observeResume: @MainActor (@escaping @MainActor () -> Void) -> any BrightnessKeyCancellation
    var enqueue: @MainActor (@escaping @MainActor () -> Void) -> Void
    var now: @MainActor () -> TimeInterval

    static var live: Self {
        Self(
            isTrusted: { AXIsProcessTrusted() },
            requestTrust: {
                let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
                _ = AXIsProcessTrustedWithOptions(options)
            },
            makeTap: { BrightnessKeyNativeTap(route: $0, disabled: $1) },
            schedule: { BrightnessKeyTimer(interval: $0, action: $1) },
            observeResume: { BrightnessKeyResumeObserver(action: $0) },
            enqueue: { action in Task { @MainActor in action() } },
            now: { ProcessInfo.processInfo.systemUptime }
        )
    }
}

/// Filters brightness input on the main run loop. Only cached target selection and
/// value-only routing happen synchronously; brightness work runs after the callback.
/// Lifecycle and media-key details are informed by Crisp; see LICENSE-THIRD-PARTY.
@MainActor
@Observable
final class BrightnessKeyService {
    var isEnabled: Bool {
        didSet {
            guard oldValue != isEnabled else { return }
            defaults.set(isEnabled, forKey: Self.enabledKey)
            if isEnabled {
                if started { activate() }
            } else {
                tearDown()
            }
        }
    }
    private(set) var isActive = false
    private(set) var needsPermission = false

    private static let enabledKey = "brightnessKeysEnabled"
    private let target: @MainActor () -> BrightnessKeyTarget?
    private let step: @MainActor (BrightnessKeyTarget, BrightnessDirection, Bool) -> Void
    private let nativeKeyActivity: @MainActor (Bool) -> Void
    private let defaults: UserDefaults
    private let dependencies: BrightnessKeyDependencies
    @ObservationIgnored private var tap: (any BrightnessKeyTap)?
    @ObservationIgnored private var watchdog: (any BrightnessKeyCancellation)?
    @ObservationIgnored private var retry: (any BrightnessKeyCancellation)?
    @ObservationIgnored private var resumeObserver: (any BrightnessKeyCancellation)?
    @ObservationIgnored private var started = false
    @ObservationIgnored private var generation: UInt64 = 0
    @ObservationIgnored private var disabledAt: TimeInterval?
    @ObservationIgnored private var held: [Key: Press] = [:]
    @ObservationIgnored private var recent: [Fingerprint: Recent] = [:]
    @ObservationIgnored private var nativeGestureActive = false

    init(
        target: @escaping @MainActor () -> BrightnessKeyTarget?,
        step: @escaping @MainActor (BrightnessKeyTarget, BrightnessDirection, Bool) -> Void,
        nativeKeyActivity: @escaping @MainActor (Bool) -> Void,
        defaults: UserDefaults = .standard,
        dependencies: BrightnessKeyDependencies = .live
    ) {
        self.target = target
        self.step = step
        self.nativeKeyActivity = nativeKeyActivity
        self.defaults = defaults
        self.dependencies = dependencies
        self.isEnabled = defaults.object(forKey: Self.enabledKey) as? Bool ?? true
    }

    isolated deinit {
        watchdog?.cancel()
        retry?.cancel()
        resumeObserver?.cancel()
        tap?.cancel()
    }

    func start() {
        started = true
        guard isEnabled else { return }
        activate()
    }

    /// Terminal until an explicit start(). Enabling the preference after this call
    /// does not reinstall a tap or observers.
    func stop() {
        started = false
        tearDown()
    }

    /// Called only from an explicit user action. Passive start/retry never prompts.
    func requestPermission() {
        dependencies.requestTrust()
        guard started, isEnabled else { return }
        activate()
    }

    private func activate() {
        guard started, isEnabled else { return }
        if resumeObserver == nil {
            resumeObserver = dependencies.observeResume { [weak self] in self?.activate() }
        }
        guard tap == nil else { return }
        needsPermission = !dependencies.isTrusted()
        if let disabledAt, dependencies.now() - disabledAt < 3 {
            startRetry()
            return
        }
        guard !needsPermission else {
            startRetry()
            return
        }
        let installationGeneration = generation
        let installed = dependencies.makeTap(
            { [weak self] event in self?.handle(event) ?? false },
            { [weak self] in
                guard let self else { return }
                // Invalidation and context release must happen outside the C callback.
                self.dependencies.enqueue { [weak self] in
                    guard let self, self.generation == installationGeneration,
                          self.started, self.isEnabled else { return }
                    self.becameUnavailable()
                }
            }
        )
        guard let installed else {
            isActive = false
            startRetry()
            return
        }
        tap = installed
        isActive = installed.isEnabled
        guard isActive else {
            becameUnavailable()
            return
        }
        retry?.cancel()
        retry = nil
        watchdog = dependencies.schedule(0.5) { [weak self] in
            guard let self, self.started, self.isEnabled, self.tap != nil else { return }
            if !self.dependencies.isTrusted() || self.tap?.isEnabled != true {
                self.becameUnavailable()
            }
        }
    }

    private func startRetry() {
        guard started, isEnabled, retry == nil else { return }
        retry = dependencies.schedule(2) { [weak self] in self?.activate() }
    }

    private func becameUnavailable() {
        guard started, isEnabled else { return }
        disabledAt = dependencies.now()
        tearDown(keepObserver: true)
        needsPermission = !dependencies.isTrusted()
        startRetry()
    }

    private func tearDown(keepObserver: Bool = false) {
        generation &+= 1
        watchdog?.cancel()
        watchdog = nil
        retry?.cancel()
        retry = nil
        tap?.cancel()
        tap = nil
        isActive = false
        if !keepObserver {
            resumeObserver?.cancel()
            resumeObserver = nil
        }
        held.removeAll()
        recent.removeAll()
        if nativeGestureActive {
            nativeGestureActive = false
            nativeKeyActivity(false)
        }
    }

    /// Returns true only when the incoming event should be consumed. Called by the
    /// tap and fixture tests, using only the caller's synchronous cached target.
    func handle(_ event: BrightnessKeyEvent) -> Bool {
        guard started, isEnabled, isActive else { return false }
        let key = Key(source: event.source, code: event.keyCode)
        let fingerprint = Fingerprint(up: event.direction == .up, phase: event.phase, repeating: event.isRepeat)
        if var previous = recent[fingerprint], !previous.paired,
           event.timestamp != 0, previous.timestamp != 0,
           areTwins(key.source, previous.key.source),
           distance(event.timestamp, previous.timestamp) <= 1_000_000 {
            previous.paired = true
            recent[fingerprint] = previous
            if event.phase == .down { held[key] = previous.press }
            else { held.removeValue(forKey: key) }
            return previous.press.consume
        }

        let press: Press
        switch event.phase {
        case .down:
            if event.isRepeat {
                // A repeat with no observed initial down must never steal a key
                // whose press began before installation or while disabled.
                guard let current = held[key], !current.released else { return false }
                press = current
            } else {
                let selected = event.allowsHandling ? target() : nil
                if let selected, selected.canControl {
                    let isNative = selected.isBuiltin && !selected.usesExtendedBrightness
                        && event.source != .function
                    press = Press(target: selected, native: isNative, fine: event.isFine)
                } else {
                    press = Press(target: nil, native: false, fine: false)
                }
                held[key] = press
            }
            dispatchDown(press, direction: event.direction)
        case .up:
            guard let current = held.removeValue(forKey: key) else { return false }
            press = current
            if !press.released {
                press.released = true
                if press.native { dispatchNative(false) }
            }
        }
        recent[fingerprint] = Recent(key: key, timestamp: event.timestamp, press: press)
        return press.consume
    }

    private func dispatchDown(_ press: Press, direction: BrightnessDirection) {
        if press.native {
            dispatchNative(true)
        } else if let selected = press.target {
            let dispatchGeneration = generation
            dependencies.enqueue { [weak self] in
                guard let self, self.started, self.isEnabled, self.isActive,
                      self.generation == dispatchGeneration else { return }
                // The owner revalidates selected.identity/canControl against its
                // latest state before doing any hardware or OSD work.
                self.step(selected, direction, press.fine)
            }
        }
    }

    private func dispatchNative(_ active: Bool) {
        let dispatchGeneration = generation
        dependencies.enqueue { [weak self] in
            guard let self, self.started, self.isEnabled, self.isActive,
                  self.generation == dispatchGeneration else { return }
            self.nativeGestureActive = active
            self.nativeKeyActivity(active)
        }
    }

    private struct Key: Hashable {
        let source: BrightnessKeyEvent.Source
        let code: UInt16
    }

    private struct Fingerprint: Hashable {
        let up: Bool
        let phase: BrightnessKeyEvent.Phase
        let repeating: Bool
    }

    private final class Press {
        let target: BrightnessKeyTarget?
        let native: Bool
        let fine: Bool
        var released = false
        var consume: Bool { target != nil && !native }
        init(target: BrightnessKeyTarget?, native: Bool, fine: Bool) {
            self.target = target
            self.native = native
            self.fine = fine
        }
    }

    private struct Recent {
        let key: Key
        let timestamp: UInt64
        let press: Press
        var paired = false
    }

    private func areTwins(_ first: BrightnessKeyEvent.Source, _ second: BrightnessKeyEvent.Source) -> Bool {
        (first == .rawMedia && second == .systemDefined)
            || (first == .systemDefined && second == .rawMedia)
    }

    private func distance(_ first: UInt64, _ second: UInt64) -> UInt64 {
        first >= second ? first - second : second - first
    }
}

@MainActor
private final class BrightnessKeyTimer: BrightnessKeyCancellation {
    private var timer: Timer?
    init(interval: TimeInterval, action: @escaping @MainActor () -> Void) {
        let timer = Timer(timeInterval: interval, repeats: true) { _ in
            MainActor.assumeIsolated { action() }
        }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }
    func cancel() { timer?.invalidate(); timer = nil }
    isolated deinit { timer?.invalidate() }
}

@MainActor
private final class BrightnessKeyResumeObserver: BrightnessKeyCancellation {
    private var activation: NSObjectProtocol?
    private var wake: NSObjectProtocol?
    init(action: @escaping @MainActor () -> Void) {
        activation = NotificationCenter.default.addObserver(
            forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { _ in MainActor.assumeIsolated { action() } }
        wake = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { _ in MainActor.assumeIsolated { action() } }
    }
    func cancel() {
        if let activation { NotificationCenter.default.removeObserver(activation) }
        if let wake { NSWorkspace.shared.notificationCenter.removeObserver(wake) }
        activation = nil
        wake = nil
    }
    isolated deinit { cancel() }
}

@MainActor
private final class BrightnessKeyTapContext {
    let route: @MainActor (BrightnessKeyEvent) -> Bool
    let disabled: @MainActor () -> Void
    init(route: @escaping @MainActor (BrightnessKeyEvent) -> Bool,
         disabled: @escaping @MainActor () -> Void) {
        self.route = route
        self.disabled = disabled
    }
}

private func brightnessKeyTapCallback(
    proxy: CGEventTapProxy, type: CGEventType, event: CGEvent,
    userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let userInfo, Thread.isMainThread else { return .passUnretained(event) }
    let context = Unmanaged<BrightnessKeyTapContext>.fromOpaque(userInfo).takeUnretainedValue()
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        MainActor.assumeIsolated { context.disabled() }
        return .passUnretained(event)
    }
    var modifiers: BrightnessKeyEvent.Modifiers = []
    if event.flags.contains(.maskShift) { modifiers.insert(.shift) }
    if event.flags.contains(.maskAlternate) { modifiers.insert(.option) }
    if event.flags.contains(.maskCommand) { modifiers.insert(.command) }
    if event.flags.contains(.maskControl) { modifiers.insert(.control) }
    let decoded: BrightnessKeyEvent?
    if type.rawValue == 14 {
        guard let nsEvent = NSEvent(cgEvent: event) else { return .passUnretained(event) }
        decoded = BrightnessKeyEvent.decode(
            rawType: type.rawValue, subtype: nsEvent.subtype.rawValue,
            data1: Int64(nsEvent.data1), modifiers: modifiers, timestamp: event.timestamp
        )
    } else {
        decoded = BrightnessKeyEvent.decode(
            rawType: type.rawValue, keyCode: event.getIntegerValueField(.keyboardEventKeycode),
            modifiers: modifiers, isRepeat: event.getIntegerValueField(.keyboardEventAutorepeat) != 0,
            timestamp: event.timestamp
        )
    }
    guard let decoded else { return .passUnretained(event) }
    let consumed = MainActor.assumeIsolated { context.route(decoded) }
    return consumed ? nil : .passUnretained(event)
}

@MainActor
private final class BrightnessKeyNativeTap: BrightnessKeyTap {
    private var port: CFMachPort?
    private var source: CFRunLoopSource?
    private var context: Unmanaged<BrightnessKeyTapContext>?
    var isEnabled: Bool { port.map { CGEvent.tapIsEnabled(tap: $0) } ?? false }

    init?(route: @escaping @MainActor (BrightnessKeyEvent) -> Bool,
          disabled: @escaping @MainActor () -> Void) {
        let context = Unmanaged.passRetained(BrightnessKeyTapContext(route: route, disabled: disabled))
        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue)
            | CGEventMask(1 << CGEventType.keyUp.rawValue) | CGEventMask(1 << 14)
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: mask, callback: brightnessKeyTapCallback, userInfo: context.toOpaque()
        ) else {
            context.release()
            return nil
        }
        guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0) else {
            CFMachPortInvalidate(port)
            context.release()
            return nil
        }
        self.context = context
        self.port = port
        self.source = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
    }

    func cancel() {
        if let port { CGEvent.tapEnable(tap: port, enable: false) }
        if let source {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            CFRunLoopSourceInvalidate(source)
        }
        if let port { CFMachPortInvalidate(port) }
        source = nil
        port = nil
        context?.release()
        context = nil
    }

    isolated deinit { cancel() }
}
