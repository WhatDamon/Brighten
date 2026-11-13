// Native brightness notifications follow Crisp's MIT DisplayServices bridge.
// See LICENSE-THIRD-PARTY. This queue never performs DDC or brightness writes.
import CoreGraphics
import Foundation

public struct NativeBrightnessSample: Sendable, Equatable {
    public let displayID: UInt32
    public let identity: String
    public let token: UUID
    public let value: Double?
}

protocol NativeBrightnessDriving: Sendable {
    func read(displayID: UInt32, identity: String) -> Double?
    func subscribe(displayID: UInt32, callback: @escaping @Sendable () -> Void)
    func unsubscribe(displayID: UInt32)
}

public final class NativeBrightnessMonitor: Sendable {
    private let state: NativeBrightnessMonitorState

    public convenience init(onChange: @escaping @Sendable (NativeBrightnessSample) -> Void) {
        self.init(driver: NativeBrightnessDriver(), onChange: onChange)
    }

    init(driver: any NativeBrightnessDriving, onChange: @escaping @Sendable (NativeBrightnessSample) -> Void) {
        state = NativeBrightnessMonitorState(driver: driver, change: onChange)
    }

    public func observe(displayID: UInt32?, identity: String?, token: UUID) {
        let state = state
        state.queue.async { state.observe(displayID: displayID, identity: identity, token: token) }
    }

    public func poll() async -> NativeBrightnessSample? {
        let state = state
        return await withCheckedContinuation { continuation in
            state.queue.async { continuation.resume(returning: state.publish()) }
        }
    }

    public func stop() {
        let state = state
        state.queue.async { state.observe(displayID: nil, identity: nil, token: UUID()) }
    }

    deinit { stop() }
}

private final class NativeBrightnessMonitorState: @unchecked Sendable {
    let queue = DispatchQueue(label: "org.damon233.brighten.native-brightness", qos: .userInitiated)
    private let driver: any NativeBrightnessDriving
    private let change: @Sendable (NativeBrightnessSample) -> Void
    private var source: (id: UInt32, identity: String, token: UUID)?

    init(driver: any NativeBrightnessDriving, change: @escaping @Sendable (NativeBrightnessSample) -> Void) {
        self.driver = driver
        self.change = change
    }

    func observe(displayID: UInt32?, identity: String?, token: UUID) {
        if let source { driver.unsubscribe(displayID: source.id) }
        source = nil
        guard let displayID, let identity else { return }
        source = (displayID, identity, token)
        driver.subscribe(displayID: displayID) { [weak self] in
            guard let self else { return }
            self.queue.async { [weak self] in
                guard let self, self.source?.token == token else { return }
                _ = self.publish()
            }
        }
        _ = publish()
    }

    func publish() -> NativeBrightnessSample? {
        guard let source else { return nil }
        let value = driver.read(displayID: source.id, identity: source.identity)
        let normalized = value.flatMap { $0.isFinite ? min(1, max(0, $0)) : nil }
        let sample = NativeBrightnessSample(displayID: source.id, identity: source.identity,
                                            token: source.token, value: normalized)
        change(sample)
        return sample
    }
}

private func nativeBrightnessChanged(
    _ context: UnsafeMutableRawPointer?, _ displayID: UInt32, _ name: UnsafeMutableRawPointer?,
    _ sender: UnsafeRawPointer?, _ info: UnsafeRawPointer?
) {
    NativeBrightnessCallbacks.shared.notify(displayID)
}

private final class NativeBrightnessDriver: NativeBrightnessDriving, @unchecked Sendable {
    private let symbols = NativeSymbols()
    private var registrations: [UInt32: UInt32] = [:]

    func read(displayID: UInt32, identity: String) -> Double? {
        guard CGDisplayIsOnline(displayID) != 0, CGDisplayIsActive(displayID) != 0,
              CGDisplayIsBuiltin(displayID) != 0,
              symbols.uuid(for: displayID) == identity, let get = symbols.getBrightness else { return nil }
        var value: Float = 0
        guard get(displayID, &value) == 0 else { return nil }
        return Double(value)
    }

    func subscribe(displayID: UInt32, callback: @escaping @Sendable () -> Void) {
        guard let register = symbols.registerBrightnessChange, symbols.unregisterBrightnessChange != nil else { return }
        let token = NativeBrightnessCallbacks.shared.add(displayID: displayID, callback: callback)
        if register(displayID, token, nativeBrightnessChanged) == 0 { registrations[displayID] = token }
        else { NativeBrightnessCallbacks.shared.remove(token) }
    }

    func unsubscribe(displayID: UInt32) {
        guard let token = registrations.removeValue(forKey: displayID) else { return }
        _ = symbols.unregisterBrightnessChange?(displayID, token)
        NativeBrightnessCallbacks.shared.remove(token)
    }
}

private final class NativeBrightnessCallbacks: @unchecked Sendable {
    static let shared = NativeBrightnessCallbacks()
    private let lock = NSLock()
    private var next: UInt32 = 0
    private var callbacks: [UInt32: (UInt32, @Sendable () -> Void)] = [:]

    func add(displayID: UInt32, callback: @escaping @Sendable () -> Void) -> UInt32 {
        lock.lock(); defer { lock.unlock() }
        repeat { next &+= 1 } while next == 0 || callbacks[next] != nil
        callbacks[next] = (displayID, callback)
        return next
    }

    func remove(_ token: UInt32) { lock.lock(); defer { lock.unlock() }; callbacks[token] = nil }

    func notify(_ displayID: UInt32) {
        lock.lock()
        let matching = callbacks.values.filter { $0.0 == displayID }.map(\.1)
        lock.unlock()
        for callback in matching { callback() }
    }
}
