import AppKit
import BrightenCore
import Observation
import SwiftUI

@MainActor
@Observable
final class MenuBarPopoverState {
    var width: CGFloat = 300
    var maximumHeight: CGFloat = 600
}

/// Owns only the status item and its native anchor. The controls remain SwiftUI.
@MainActor
final class MenuBarController: NSObject, NSPopoverDelegate {
    private let statusItem: NSStatusItem
    private let popover = NSPopover()
    private let hosting: NSHostingController<AnyView>
    private let presentation: MenuBarPopoverState
    private let defaults: UserDefaults
    private let synchronize: @MainActor () async -> Void
    private var synchronization: Task<Void, Never>?
    private var defaultsObserver: NSObjectProtocol?
    private var screenObserver: NSObjectProtocol?
    private var spaceObserver: NSObjectProtocol?
    private var visibilityObservation: NSKeyValueObservation?
    private var sizeObservation: NSKeyValueObservation?
    private weak var anchorButton: NSStatusBarButton?
    private var anchorScreenID: UInt32?
    private var isStopped = false

    init<Content: View>(presentation: MenuBarPopoverState, defaults: UserDefaults = .standard,
                        synchronize: @escaping @MainActor () async -> Void,
                        @ViewBuilder content: () -> Content) {
        self.presentation = presentation
        self.defaults = defaults
        self.synchronize = synchronize
        hosting = NSHostingController(rootView: AnyView(content()))
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()

        statusItem.autosaveName = "Brighten"
        statusItem.behavior = .removalAllowed
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "sun.max", accessibilityDescription: "Brighten")
            button.image?.isTemplate = true
            button.toolTip = "Brighten"
            button.setAccessibilityLabel("Brighten")
            button.identifier = NSUserInterfaceItemIdentifier("BrightenMenuBarButton")
            button.target = self
            button.action = #selector(togglePopover(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        hosting.sizingOptions = [.preferredContentSize]
        popover.contentViewController = hosting
        popover.behavior = .transient
        popover.delegate = self
        sizeObservation = hosting.observe(\.preferredContentSize, options: [.new]) { [weak self] _, _ in
            Task { @MainActor [weak self] in self?.resizePopover() }
        }

        defaultsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.updateVisibility() } }
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.close() } }
        spaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in MainActor.assumeIsolated { self?.close() } }
        visibilityObservation = statusItem.observe(\.isVisible, options: [.new]) { [weak self] _, _ in
            Task { @MainActor [weak self] in
                guard let self, !self.isStopped else { return }
                let visible = self.statusItem.isVisible
                if self.defaults.object(forKey: "showMenuBarIcon") as? Bool != visible {
                    self.defaults.set(visible, forKey: "showMenuBarIcon")
                }
                if !visible { self.close() }
            }
        }
        updateVisibility()
    }

    isolated deinit { stop() }

    private func updateVisibility() {
        guard !isStopped else { return }
        let visible = defaults.object(forKey: "showMenuBarIcon") as? Bool ?? true
        if !visible { close() }
        if statusItem.isVisible != visible { statusItem.isVisible = visible }
    }

    @objc private func togglePopover(_ sender: NSStatusBarButton) {
        guard !isStopped, statusItem.isVisible, let window = sender.window,
              let screen = window.screen else { return }
        if popover.isShown, anchorScreenID == screen.displayID {
            close()
            return
        }

        let anchor = window.convertToScreen(sender.convert(sender.bounds, to: nil))
        presentation.width = min(300, max(1, screen.visibleFrame.width - 24))
        presentation.maximumHeight = MenuBarPopoverLayout.maximumContentHeight(in: screen.visibleFrame, below: anchor)
        anchorButton?.highlight(false)
        anchorButton = sender
        anchorScreenID = screen.displayID
        hosting.view.layoutSubtreeIfNeeded()
        resizePopover()
        // Anchor to the actual clicked button, never the mouse's current screen
        // or a remembered global frame. AppKit handles horizontal edge avoidance.
        popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
        sender.highlight(popover.isShown)
        synchronization?.cancel()
        synchronization = Task { [synchronize] in await synchronize() }
    }

    private func resizePopover() {
        guard !isStopped else { return }
        let preferred = hosting.preferredContentSize.height
        let height = preferred.isFinite && preferred > 0 ? preferred : 240
        let size = NSSize(width: presentation.width, height: min(height, presentation.maximumHeight))
        if popover.contentSize != size { popover.contentSize = size }
    }

    func close() {
        synchronization?.cancel()
        synchronization = nil
        popover.performClose(nil)
        clearAnchor()
    }

    func popoverDidClose(_ notification: Notification) {
        synchronization?.cancel()
        synchronization = nil
        clearAnchor()
    }

    private func clearAnchor() {
        anchorButton?.highlight(false)
        anchorButton = nil
        anchorScreenID = nil
    }

    func stop() {
        guard !isStopped else { return }
        isStopped = true
        visibilityObservation?.invalidate()
        visibilityObservation = nil
        sizeObservation?.invalidate()
        sizeObservation = nil
        close()
        if let defaultsObserver { NotificationCenter.default.removeObserver(defaultsObserver) }
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
        if let spaceObserver { NSWorkspace.shared.notificationCenter.removeObserver(spaceObserver) }
        defaultsObserver = nil
        screenObserver = nil
        spaceObserver = nil
        NSStatusBar.system.removeStatusItem(statusItem)
    }
}
