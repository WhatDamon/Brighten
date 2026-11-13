import AppKit
import BrightenCore
import Observation
import SwiftUI

@MainActor
@Observable
final class OSDPresentation {
    var level = 0.5
    var maximum = 1.0
    var isVisible = false
    var isHovered = false
    var isEditing = false
    var isAccessibilityFocused = false
    var upperLimitAttempt = 0
    var traditionalSide = OSDLayout.traditionalSize.width
    var horizontalScale: CGFloat = 1

    var accessibilityValue: String {
        level.formatted(.percent.precision(.fractionLength(0)))
    }
}

@MainActor
@Observable
final class OSDController {
    let presentation = OSDPresentation()
    private let appearance: OSDAppearance
    private var usesTraditionalWindow: Bool { appearance == .traditionalGlass || appearance == .legacy }
    private(set) var displayID: CGDirectDisplayID?
    @ObservationIgnored var onLevelChange: (@MainActor (CGDirectDisplayID, Double) -> Void)?
    @ObservationIgnored private var editingDisplayID: CGDirectDisplayID?
    @ObservationIgnored private var panel: OSDPanel?
    @ObservationIgnored private var dismissal: Task<Void, Never>?
    @ObservationIgnored private var traditionalFadeTimer: Timer?
    @ObservationIgnored private var screenObserver: NSObjectProtocol?
    @ObservationIgnored private var presentationID = UUID()
    @ObservationIgnored private var hoverGate: OSDHoverGate?

    init(appearance: OSDAppearance = .system) {
        if #available(macOS 26.0, *) {
            self.appearance = appearance
        } else {
            self.appearance = appearance.requiresLiquidGlass ? .legacy : appearance
        }
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.hide() }
        }
    }

    isolated deinit {
        dismissal?.cancel()
        traditionalFadeTimer?.invalidate()
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
    }

    func show(value: Double, on screen: NSScreen, previousValue: Double? = nil, maximum: Double = 1) {
        guard maximum.isFinite, maximum > 0 else { return }
        presentation.maximum = maximum
        guard apply(value: value, previousValue: previousValue) else { return }
        if !presentation.isVisible || displayID != screen.displayID {
            hoverGate = OSDHoverGate(pointerAtPresentation: NSEvent.mouseLocation)
            presentation.isHovered = false
        }
        presentationID = UUID()
        displayID = screen.displayID
        dismissal?.cancel()
        traditionalFadeTimer?.invalidate()
        traditionalFadeTimer = nil
        let frame = usesTraditionalWindow
            ? OSDLayout.traditionalGlassFrame(in: screen.visibleFrame)
            : OSDLayout.frame(in: screen.visibleFrame, size: appearance == .tahoe ? OSDLayout.tahoeSize : OSDLayout.size)
        presentation.traditionalSide = frame.width
        let baseSize = appearance == .tahoe ? OSDLayout.tahoeSize : OSDLayout.size
        presentation.horizontalScale = frame.width / baseSize.width
        let panelFrame = frame.insetBy(dx: -16, dy: -16)
        let panel = panel ?? makePanel(frame: panelFrame)
        self.panel = panel
        if !panel.isVisible || panel.frame != panelFrame {
            var layoutTransaction = Transaction(animation: nil)
            layoutTransaction.disablesAnimations = true
            withTransaction(layoutTransaction) {
                panel.setFrame(panelFrame, display: false)
                // Establish geometry before visibility changes, without
                // intercepting level animations on an already placed panel.
                panel.contentView?.layoutSubtreeIfNeeded()
            }
        }
        if usesTraditionalWindow {
            // Native classic OSD resets the window alpha before ordering front.
            // Fade the entire glass window, rather than SwiftUI content opacity.
            panel.alphaValue = 1
            presentation.isVisible = true
            panel.orderFrontRegardless()
        } else {
            panel.orderFrontRegardless()
            withAnimation(OSDMotion.presentation) { presentation.isVisible = true }
        }
        scheduleDismissal()
    }

    func update(value: Double) {
        guard apply(value: value) else { return }
    }

    func setHovered(_ hovered: Bool) {
        guard presentation.isVisible else { return }
        presentation.isHovered = hoverGate?.update(isInside: hovered, pointer: NSEvent.mouseLocation) ?? false
        scheduleDismissal()
    }

    func setEditing(_ editing: Bool) {
        presentation.isEditing = editing
        editingDisplayID = editing ? displayID : nil
        scheduleDismissal()
    }

    func setAccessibilityFocused(_ focused: Bool) {
        guard presentation.isVisible else { return }
        presentation.isAccessibilityFocused = focused
        scheduleDismissal()
    }

    func adjustAccessibility(_ direction: AccessibilityAdjustmentDirection) {
        guard presentation.isVisible, let displayID else { return }
        let value: Double
        switch direction {
        case .increment: value = presentation.level + 1.0 / 16
        case .decrement: value = max(0, presentation.level - 1.0 / 16)
        @unknown default: return
        }
        onLevelChange?(displayID, value)
    }

    @discardableResult
    private func apply(value: Double, previousValue: Double? = nil) -> Bool {
        guard let previous = BrightnessLevel((previousValue ?? presentation.level) / presentation.maximum),
              let update = BrightnessUpdate(from: previous, requested: value / presentation.maximum) else { return false }
        presentation.level = update.level.value * presentation.maximum
        if update.isUpperLimitAttempt { presentation.upperLimitAttempt &+= 1 }
        return true
    }

    private func scheduleDismissal() {
        let action = OSDDismissalPolicy.action(
            isVisible: presentation.isVisible,
            isHovered: presentation.isHovered,
            isEditing: presentation.isEditing || presentation.isAccessibilityFocused
        )
        guard action != .preserve else { return }
        dismissal?.cancel()
        dismissal = nil
        traditionalFadeTimer?.invalidate()
        traditionalFadeTimer = nil
        guard action == .restart else { return }

        if usesTraditionalWindow {
            scheduleTraditionalDismissal()
            return
        }

        dismissal = Task { [weak self] in
            do {
                // The modern DisplayBrightnessSystemBannerContent requests 1s.
                try await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, let self else { return }
                let id = self.presentationID
                withAnimation(OSDMotion.presentation, completionCriteria: .logicallyComplete) {
                    self.presentation.isVisible = false
                } completion: { [weak self] in
                    guard let self, self.presentationID == id, !self.presentation.isVisible else { return }
                    self.panel?.orderOut(nil)
                }
            } catch {
                // A new value extends the current presentation's lifetime.
            }
        }
    }

    private func scheduleTraditionalDismissal() {
        let timeline = TraditionalOSDTimeline(presentedAt: Date(), modifierFlags: NSEvent.modifierFlags.rawValue)
        let id = presentationID
        let timer = Timer(fire: timeline.fadeStartsAt,
                          interval: TraditionalOSDTimeline.updateInterval, repeats: true) { [weak self] _ in
            // The timer is installed exclusively on the main run loop below.
            MainActor.assumeIsolated {
                guard let self, self.presentationID == id else { return }
                let date = Date()
                if date >= timeline.endsAt {
                    self.traditionalFadeTimer?.invalidate()
                    self.traditionalFadeTimer = nil
                    // Match the helper: orderOut at the deadline, leaving any
                    // final window removal to AppKit instead of a second fade.
                    self.panel?.orderOut(nil)
                    self.presentation.isVisible = false
                } else {
                    self.panel?.alphaValue = timeline.alpha(at: date)
                }
            }
        }
        traditionalFadeTimer = timer
        RunLoop.main.add(timer, forMode: .default)
    }

    func hide() {
        dismissal?.cancel()
        dismissal = nil
        traditionalFadeTimer?.invalidate()
        traditionalFadeTimer = nil
        presentationID = UUID()
        hoverGate = nil
        presentation.isVisible = false
        presentation.isHovered = false
        presentation.isEditing = false
        presentation.isAccessibilityFocused = false
        displayID = nil
        editingDisplayID = nil
        panel?.orderOut(nil)
    }

    private func makePanel(frame: CGRect) -> OSDPanel {
        let panel = OSDPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.title = L10n.text("Brightness indicator")
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.acceptsMouseMovedEvents = true
        panel.ignoresMouseEvents = usesTraditionalWindow
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
        if appearance == .legacy {
            panel.contentView = OSDHostingView(rootView:
                LegacyOSDView(presentation: presentation).padding(16)
            )
        } else if #available(macOS 26.0, *), appearance == .traditionalGlass {
            panel.contentView = OSDHostingView(rootView:
                TraditionalGlassOSDView(presentation: presentation)
                    .padding(16)
            )
        } else if #available(macOS 26.0, *), appearance == .tahoe {
            panel.contentView = OSDHostingView(rootView:
                TahoeOSDView(
                    presentation: presentation,
                    onValueChange: { [weak self] value in
                        guard let self, let displayID = self.editingDisplayID ?? self.displayID else { return }
                        self.onLevelChange?(displayID, value)
                    },
                    onHoverChange: { [weak self] in self?.setHovered($0) },
                    onEditingChange: { [weak self] in self?.setEditing($0) },
                    onAccessibilityFocusChange: { [weak self] in self?.setAccessibilityFocused($0) },
                    onAccessibilityAdjustment: { [weak self] in self?.adjustAccessibility($0) }
                ).padding(16)
            )
        } else if #available(macOS 26.0, *) {
            panel.contentView = OSDHostingView(
                rootView: BrightnessOSDView(
                    presentation: presentation,
                    onValueChange: { [weak self] value in
                        guard let self, let displayID = self.editingDisplayID ?? self.displayID else { return }
                        self.onLevelChange?(displayID, value)
                    },
                    onHoverChange: { [weak self] in self?.setHovered($0) },
                    onEditingChange: { [weak self] in self?.setEditing($0) },
                    onAccessibilityFocusChange: { [weak self] in self?.setAccessibilityFocused($0) },
                    onAccessibilityAdjustment: { [weak self] in self?.adjustAccessibility($0) }
                ).padding(16)
            )
        } else {
            panel.contentView = OSDHostingView(rootView:
                LegacyOSDView(presentation: presentation).padding(16)
            )
        }
        return panel
    }
}

private final class OSDHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private final class OSDPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    // SystemBannerWindow keeps its glass active without taking keyboard focus.
    @objc(_hasActiveAppearance) private func osdHasActiveAppearance() -> Bool { true }
    @objc(_hasActiveControls) private func osdHasActiveControls() -> Bool { true }
    @objc(hasKeyAppearance) private func osdHasKeyAppearance() -> Bool { true }
}
