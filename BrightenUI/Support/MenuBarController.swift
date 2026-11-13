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
final class MenuBarController: NSObject, NSWindowDelegate {
    private let statusItem: NSStatusItem
    private var panel: MenuBarPanel?
    private var hosting: NSHostingController<AnyView>?
    private let makeContent: @MainActor () -> AnyView
    private let presentation: MenuBarPopoverState
    private let defaults: UserDefaults
    private let synchronize: @MainActor () async -> Void
    private var synchronization: Task<Void, Never>?
    private var defaultsObserver: NSObjectProtocol?
    private var screenObserver: NSObjectProtocol?
    private var spaceObserver: NSObjectProtocol?
    private var visibilityObservation: NSKeyValueObservation?
    private var sizeObservation: NSKeyValueObservation?
    private var localEventMonitor: Any?
    private var globalEventMonitor: Any?
    private weak var anchorButton: NSStatusBarButton?
    private var anchorScreenID: UInt32?
    private var isStopped = false

    init<Content: View>(presentation: MenuBarPopoverState, defaults: UserDefaults = .standard,
                        synchronize: @escaping @MainActor () async -> Void,
                        @ViewBuilder content: @escaping @MainActor () -> Content) {
        self.presentation = presentation
        self.defaults = defaults
        self.synchronize = synchronize
        makeContent = { AnyView(content()) }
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
            button.action = #selector(togglePanel(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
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

    private func preparePanel() -> MenuBarPanel {
        if let panel { return panel }
        let hosting = NSHostingController(rootView: makeContent())
        let panel = MenuBarPanel(contentController: hosting)
        self.hosting = hosting
        self.panel = panel
        hosting.sizingOptions = [.preferredContentSize]
        panel.delegate = self
        panel.onDismiss = { [weak self] in self?.close() }
        sizeObservation = hosting.observe(\.preferredContentSize, options: [.new]) { [weak self] _, _ in
            Task { @MainActor [weak self] in self?.resizePanel() }
        }
        return panel
    }

    private func updateVisibility() {
        guard !isStopped else { return }
        let visible = defaults.object(forKey: "showMenuBarIcon") as? Bool ?? true
        if !visible { close() }
        if statusItem.isVisible != visible { statusItem.isVisible = visible }
    }

    @objc private func togglePanel(_ sender: NSStatusBarButton) {
        guard !isStopped, statusItem.isVisible, let window = sender.window,
              let screen = window.screen else { return }
        if panel?.isVisible == true, anchorScreenID == screen.displayID {
            close()
            return
        }

        let anchor = window.convertToScreen(sender.convert(sender.bounds, to: nil))
        presentation.width = min(300, max(1, screen.visibleFrame.width - 16))
        presentation.maximumHeight = MenuBarPopoverLayout.maximumContentHeight(in: screen.visibleFrame, below: anchor)
        anchorButton?.highlight(false)
        anchorButton = sender
        anchorScreenID = screen.displayID
        let panel = preparePanel()
        hosting?.view.layoutSubtreeIfNeeded()
        resizePanel()
        // Anchor to the actual clicked button, never the mouse's current screen
        // or a remembered global frame. Resizing keeps its top edge anchored.
        panel.makeKeyAndOrderFront(nil)
        sender.highlight(panel.isVisible)
        startEventMonitors()
        synchronization?.cancel()
        synchronization = Task { [synchronize] in await synchronize() }
    }

    private func resizePanel() {
        guard !isStopped, let panel, let hosting, let button = anchorButton, let window = button.window,
              let screen = window.screen else { return }
        let anchor = window.convertToScreen(button.convert(button.bounds, to: nil))
        let preferred = hosting.preferredContentSize.height
        let height = preferred.isFinite && preferred > 0 ? preferred : 240
        let frame = MenuBarPopoverLayout.frame(contentSize: NSSize(width: presentation.width, height: height),
                                               in: screen.visibleFrame, below: anchor)
        if panel.frame != frame {
            panel.setFrame(frame, display: true)
            panel.invalidateShadow()
        }
    }

    func close() {
        synchronization?.cancel()
        synchronization = nil
        panel?.orderOut(nil)
        stopEventMonitors()
        clearAnchor()
    }

    func windowDidResignKey(_ notification: Notification) {
        if let button = anchorButton, let window = button.window {
            let frame = window.convertToScreen(button.convert(button.bounds, to: nil))
            // The status button's mouse-up action owns toggling. Closing on its
            // mouse-down would make the same click immediately reopen the menu.
            if frame.contains(NSEvent.mouseLocation) { return }
        }
        close()
    }

    private func startEventMonitors() {
        guard localEventMonitor == nil else { return }
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        localEventMonitor = NSEvent.addLocalMonitorForEvents(matching: clicks) { [weak self] event in
            MainActor.assumeIsolated {
                guard let self, self.panel?.isVisible == true else { return }
                // Let a second click on the status button reach its toggle action.
                if event.window !== self.panel, event.window !== self.anchorButton?.window { self.close() }
            }
            return event
        }
        globalEventMonitor = NSEvent.addGlobalMonitorForEvents(matching: clicks) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
    }

    private func stopEventMonitors() {
        if let localEventMonitor { NSEvent.removeMonitor(localEventMonitor) }
        if let globalEventMonitor { NSEvent.removeMonitor(globalEventMonitor) }
        localEventMonitor = nil
        globalEventMonitor = nil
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
        panel?.close()
        panel = nil
        hosting = nil
    }
}
