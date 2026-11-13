import AppKit
import BrightenCore
import Foundation

/// Chooses presentation only; it never reads or writes a display's brightness.
@MainActor
final class OSDStyleController: BrightnessOSDProviding {
    private let preferences: OSDAppearancePreferences
    private let modern: any BrightnessOSDProviding
    private let tahoe: any BrightnessOSDProviding
    private let glass: any BrightnessOSDProviding
    private let legacy: any BrightnessOSDProviding
    private let traditional: any TraditionalOSDDisplaying
    private let now: @MainActor () -> TimeInterval
    private let modifierFlags: @MainActor () -> UInt
    private var nativePresentation: NativePresentation?
    private var nativeDismissal: Task<Void, Never>?
    private var lastNativeDisplayID: UInt32?
    private var local: any BrightnessOSDProviding {
        switch preferences.appearance {
        case .tahoe: tahoe
        case .traditionalGlass: glass
        case .legacy: legacy
        default: preferences.supportsLiquidGlass ? modern : legacy
        }
    }

    var displayID: UInt32? {
        if let nativePresentation, now() < nativePresentation.until { return nativePresentation.displayID }
        return local.displayID
    }
    var isVisible: Bool {
        if let nativePresentation, now() < nativePresentation.until { return true }
        return local.isVisible
    }
    var onLevelChange: (@MainActor (UInt32, Double) -> Void)? {
        get { modern.onLevelChange }
        set {
            modern.onLevelChange = newValue
            tahoe.onLevelChange = newValue
            glass.onLevelChange = newValue
            legacy.onLevelChange = newValue
        }
    }

    init(preferences: OSDAppearancePreferences, modern: any BrightnessOSDProviding = OSDController(),
         tahoe: any BrightnessOSDProviding = OSDController(appearance: .tahoe),
         glass: any BrightnessOSDProviding = OSDController(appearance: .traditionalGlass),
         legacy: any BrightnessOSDProviding = OSDController(appearance: .legacy),
         traditional: any TraditionalOSDDisplaying = TraditionalOSD(),
         now: @escaping @MainActor () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
         modifierFlags: @escaping @MainActor () -> UInt = { NSEvent.modifierFlags.rawValue }) {
        self.preferences = preferences
        self.modern = modern
        self.tahoe = tahoe
        self.glass = glass
        self.legacy = legacy
        self.traditional = traditional
        self.now = now
        self.modifierFlags = modifierFlags
        preferences.onChange = { [weak self] in self?.hide() }
    }

    isolated deinit { hide() }

    func show(value: Double, for displayID: UInt32, previousValue: Double?, maximum: Double) {
        guard TraditionalOSDRequest(displayID: displayID, value: value, maximum: maximum) != nil else { return }
        if preferences.appearance != .traditional {
            clearTraditional()
            local.show(value: value, for: displayID, previousValue: previousValue, maximum: maximum)
        } else {
            modern.hide()
            tahoe.hide()
            glass.hide()
            legacy.hide()
            if let previous = lastNativeDisplayID, previous != displayID { traditional.hide(displayID: previous) }
            let hold = TraditionalOSDTimeline.holdDuration(modifierFlags: modifierFlags())
            let presentation = NativePresentation(id: UUID(), displayID: displayID,
                value: min(maximum, max(0, value)), maximum: maximum, until: now() + hold)
            nativePresentation = presentation
            lastNativeDisplayID = displayID
            nativeDismissal?.cancel()
            nativeDismissal = Task { [weak self] in
                do {
                    let remaining = max(0, presentation.until - (self?.now() ?? presentation.until))
                    try await Task.sleep(for: .seconds(remaining))
                    guard !Task.isCancelled, let self,
                          self.nativePresentation?.id == presentation.id else { return }
                    self.clearTraditional()
                } catch {
                    // Only a new presentation, explicit hide, or fallback cancels this deadline.
                }
            }
            send(presentation)
        }
    }

    func update(value: Double) {
        guard var presentation = nativePresentation else { local.update(value: value); return }
        guard value.isFinite, now() < presentation.until else { return }
        presentation.value = min(presentation.maximum, max(0, value))
        nativePresentation = presentation
        send(presentation)
    }

    func hide() {
        clearTraditional()
        modern.hide()
        tahoe.hide()
        glass.hide()
        legacy.hide()
    }

    private func clearTraditional() {
        nativeDismissal?.cancel()
        nativeDismissal = nil
        nativePresentation = nil
        if let lastNativeDisplayID { traditional.hide(displayID: lastNativeDisplayID) }
        lastNativeDisplayID = nil
    }

    private func send(_ presentation: NativePresentation) {
        // The helper truncates milliseconds to whole seconds. Keep its hold
        // nonzero; nativeDismissal starts the fade at the original deadline.
        let multiplier = TraditionalOSDTimeline.holdDuration(modifierFlags: modifierFlags())
        let seconds = max(1, ((presentation.until - now()) / multiplier).rounded(.up))
        guard let request = TraditionalOSDRequest(displayID: presentation.displayID,
            value: presentation.value, maximum: presentation.maximum,
            millisecondsUntilFade: UInt32(seconds) * 1000) else { return }
        traditional.show(request) { [weak self] in self?.fallback(presentationID: presentation.id) }
    }

    private func fallback(presentationID: UUID) {
        guard let presentation = nativePresentation, presentation.id == presentationID,
              now() < presentation.until else { return }
        clearTraditional()
        local.show(value: presentation.value, for: presentation.displayID,
                   previousValue: nil, maximum: presentation.maximum)
    }

    private struct NativePresentation {
        let id: UUID
        let displayID: UInt32
        var value: Double
        let maximum: Double
        let until: TimeInterval
    }
}
