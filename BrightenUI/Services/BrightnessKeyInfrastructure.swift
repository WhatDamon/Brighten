import AppKit
@preconcurrency import ApplicationServices
import BrightenCore
import CoreGraphics

// OS integration for the brightness key tap: the run-loop timer, resume
// observer, CGEvent tap and its C callback. Split out of BrightnessKeyService
// because none of it is needed to reason about routing decisions.
//
// These types stay internal (not private) because BrightnessKeyDependencies.live
// constructs them from BrightnessKeyService.swift.

@MainActor
final class BrightnessKeyTimer: BrightnessKeyCancellation {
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
final class BrightnessKeyResumeObserver: BrightnessKeyCancellation {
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
final class BrightnessKeyTapContext {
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
final class BrightnessKeyNativeTap: BrightnessKeyTap {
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
