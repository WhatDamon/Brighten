import BrightenCore
import Foundation
import Observation

struct AutoBrightnessDisplay: Equatable, Sendable {
    let id: UInt32
    let identity: String
    let isBuiltin: Bool
    let level: Double
    let maximum: Double
    let canControl: Bool
    let isBusy: Bool
}

@MainActor
protocol AutoBrightnessMonitoring: AnyObject {
    func observe(displayID: UInt32, identity: String, change: @escaping @MainActor @Sendable (Double?) -> Void)
    func poll() async
    func stop()
}

/// Follows the native brightness source, not DDC polling or guessed ambient lux.
/// Crisp's relative-offset approach is adapted to stable identities and manual
/// keyboard intent. See LICENSE-THIRD-PARTY.
@MainActor
@Observable
final class AutoBrightnessService {
    var isEnabled: Bool {
        didSet {
            guard !isStopped else { return }
            defaults.set(isEnabled, forKey: "brightness.auto.enabled")
            suspend()
            reconcile()
        }
    }
    private(set) var hasBuiltin = false
    private(set) var isPaused = true
    // Resetting observation is not a failed reading. Keep pending startup and
    // reconnects separate from an actual unavailable-source notification.
    var isSourceUnavailable: Bool { isEnabled && hasBuiltin && hasReceivedSourceUpdate && isPaused }
    private var hasReceivedSourceUpdate = false
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let source: any AutoBrightnessMonitoring
    @ObservationIgnored private let displays: @MainActor () -> [AutoBrightnessDisplay]
    @ObservationIgnored private let apply: @MainActor (UInt32, Double) -> Void
    @ObservationIgnored private let nativeRead: @MainActor (UInt32, Double) -> Void
    @ObservationIgnored private let automaticallyPoll: Bool
    @ObservationIgnored private var observed: AutoBrightnessDisplay?
    @ObservationIgnored private var epoch = UUID()
    @ObservationIgnored private var follow: [String: BrightnessFollowState] = [:]
    @ObservationIgnored private var lastNative: Double?
    @ObservationIgnored private var isStopped = false
    @ObservationIgnored private var manualGesture = false
    @ObservationIgnored private var rebaseAfterManual = false
    @ObservationIgnored private var polling: Task<Void, Never>?
    @ObservationIgnored private var settling: Task<Void, Never>?

    init(defaults: UserDefaults = .standard, source: any AutoBrightnessMonitoring = NativeBrightnessSource(),
         displays: @escaping @MainActor () -> [AutoBrightnessDisplay],
         apply: @escaping @MainActor (UInt32, Double) -> Void,
         nativeRead: @escaping @MainActor (UInt32, Double) -> Void,
         automaticallyPoll: Bool = true) {
        self.defaults = defaults
        self.source = source
        self.displays = displays
        self.apply = apply
        self.nativeRead = nativeRead
        self.automaticallyPoll = automaticallyPoll
        isEnabled = defaults.object(forKey: "brightness.auto.enabled") as? Bool ?? true
    }

    func reconcile() {
        guard !isStopped else { return }
        let candidates = displays()
        let builtin = candidates.first { $0.isBuiltin && $0.canControl }
        hasBuiltin = builtin != nil
        guard isEnabled, let builtin else { suspend(); return }
        guard observed?.id != builtin.id || observed?.identity != builtin.identity else { return }
        suspend()
        observed = builtin
        let current = epoch
        source.observe(displayID: builtin.id, identity: builtin.identity) { [weak self] level in
            guard let self, self.epoch == current, !self.isStopped else { return }
            self.receive(level)
        }
        guard automaticallyPoll else { return }
        polling = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(2)) } catch { return }
                guard let self, self.epoch == current, self.isEnabled else { return }
                await self.source.poll()
            }
        }
    }

    func suspend() {
        hasReceivedSourceUpdate = false
        epoch = UUID()
        polling?.cancel(); polling = nil
        settling?.cancel(); settling = nil
        source.stop()
        observed = nil
        lastNative = nil
        follow.removeAll()
        manualGesture = false
        rebaseAfterManual = false
        isPaused = true
    }

    func stop() {
        isStopped = true
        suspend()
    }

    func manualAdjustment(displayID: UInt32) {
        guard !isStopped, isEnabled, let observed,
              let target = displays().first(where: { $0.id == displayID }) else { return }
        if target.isBuiltin {
            guard target.id == observed.id else { return }
            nativeKeyActivity(true)
            nativeKeyActivity(false)
        } else if let lastNative {
            follow[target.identity, default: .init()].rebase(builtin: lastNative, external: target.level)
        }
    }

    func nativeKeyActivity(_ active: Bool) {
        guard !isStopped, isEnabled else { return }
        settling?.cancel(); settling = nil
        manualGesture = true
        if !active {
            settling = Task { [weak self] in
                do { try await Task.sleep(for: .milliseconds(350)) } catch { return }
                await self?.finishManualGesture()
            }
        }
    }

    func finishManualGesture() async {
        settling?.cancel(); settling = nil
        manualGesture = false
        rebaseAfterManual = true
        // A post-key read remains manual even if only the slower fallback is
        // available. A timer alone must not turn that read into ambient input.
        await source.poll()
    }

    private func receive(_ value: Double?) {
        guard isEnabled, let observed, let currentSource = displays().first(where: {
            $0.id == observed.id && $0.identity == observed.identity && $0.isBuiltin && $0.canControl
        }) else { return }
        hasReceivedSourceUpdate = true
        guard let value, value.isFinite else {
            isPaused = true
            lastNative = nil
            follow.removeAll()
            return
        }
        let level = min(1, max(0, value))
        nativeRead(observed.id, level)
        let followers = displays().filter { !$0.isBuiltin && $0.canControl }
        let first = lastNative == nil
        lastNative = level
        isPaused = false
        for display in followers {
            if first || manualGesture || rebaseAfterManual || currentSource.isBusy {
                follow[display.identity, default: .init()].rebase(builtin: level, external: display.level)
                continue
            }
            guard let target = follow[display.identity, default: .init()].target(
                builtin: level, external: display.level, maximum: display.maximum, canApply: !display.isBusy
            ) else { continue }
            apply(display.id, target)
        }
        if !currentSource.isBusy && !manualGesture { rebaseAfterManual = false }
    }
}
