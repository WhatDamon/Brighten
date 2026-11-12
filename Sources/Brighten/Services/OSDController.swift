import AppKit
import BrightenCore
import Observation
import SwiftUI

@MainActor
@Observable
final class OSDPresentation {
    var level = 0.5
    var isVisible = false
    var isHovered = false
    var isEditing = false
    var upperLimitAttempt = 0
}

@MainActor
@Observable
final class OSDController {
    let presentation = OSDPresentation()
    private(set) var displayID: CGDirectDisplayID?
    @ObservationIgnored var onLevelChange: (@MainActor (CGDirectDisplayID, Double) -> Void)?
    @ObservationIgnored private var editingDisplayID: CGDirectDisplayID?
    private(set) var isPinned = false
    @ObservationIgnored private var panel: OSDPanel?
    @ObservationIgnored private var dismissal: Task<Void, Never>?
    @ObservationIgnored private var screenObserver: NSObjectProtocol?

    init() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.hide() }
        }
    }

    func show(value: Double, on screen: NSScreen, previousValue: Double? = nil) {
        guard apply(value: value, previousValue: previousValue) else { return }
        displayID = screen.displayID
        dismissal?.cancel()
        let panel = panel ?? makePanel()
        self.panel = panel
        let frame = OSDLayout.frame(in: screen.visibleFrame)
        panel.setFrame(frame.insetBy(dx: -16, dy: -16), display: false)
        panel.orderFrontRegardless()
        presentation.isVisible = true
        scheduleDismissal()
    }

    func update(value: Double) {
        guard apply(value: value) else { return }
        scheduleDismissal()
    }

    func setHovered(_ hovered: Bool) {
        presentation.isHovered = hovered
        scheduleDismissal()
    }

    func setEditing(_ editing: Bool) {
        presentation.isEditing = editing
        editingDisplayID = editing ? displayID : nil
        scheduleDismissal()
    }

    func setPinned(_ pinned: Bool) {
        isPinned = pinned
        scheduleDismissal()
    }

    @discardableResult
    private func apply(value: Double, previousValue: Double? = nil) -> Bool {
        guard let previous = BrightnessLevel(previousValue ?? presentation.level),
              let update = BrightnessUpdate(from: previous, requested: value) else { return false }
        presentation.level = update.level.value
        if update.isUpperLimitAttempt { presentation.upperLimitAttempt &+= 1 }
        return true
    }

    private func scheduleDismissal() {
        let action = OSDDismissalPolicy.action(
            isVisible: presentation.isVisible,
            isPinned: isPinned,
            isHovered: presentation.isHovered,
            isEditing: presentation.isEditing
        )
        guard action != .preserve else { return }
        dismissal?.cancel()
        dismissal = nil
        guard action == .restart else { return }

        dismissal = Task { [weak self] in
            do {
                try await Task.sleep(for: .milliseconds(1500))
                guard !Task.isCancelled, let self else { return }
                self.presentation.isVisible = false
                try await Task.sleep(for: .milliseconds(220))
                guard !Task.isCancelled else { return }
                self.panel?.orderOut(nil)
            } catch {
                // A new value extends the current presentation's lifetime.
            }
        }
    }

    func hide() {
        dismissal?.cancel()
        dismissal = nil
        presentation.isVisible = false
        presentation.isHovered = false
        presentation.isEditing = false
        displayID = nil
        editingDisplayID = nil
        panel?.orderOut(nil)
    }

    private func makePanel() -> OSDPanel {
        let panel = OSDPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.title = "亮度提示"
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.acceptsMouseMovedEvents = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
        panel.contentView = OSDHostingView(
            rootView: BrightnessOSDView(
                presentation: presentation,
                onValueChange: { [weak self] value in
                    guard let self, let displayID = self.editingDisplayID ?? self.displayID else { return }
                    self.onLevelChange?(displayID, value)
                },
                onHoverChange: { [weak self] in self?.setHovered($0) },
                onEditingChange: { [weak self] in self?.setEditing($0) }
            ).padding(16)
        )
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
