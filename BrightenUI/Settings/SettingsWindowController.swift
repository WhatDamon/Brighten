import AppKit
import BrightenCore
import SwiftUI

/// Older systems host the same SwiftUI settings in one lazily created window.
@MainActor
final class SettingsWindowController: NSWindowController, SettingsPresenting, NSToolbarDelegate {
    private let content: @MainActor () -> AnyView
    private let navigation: SettingsNavigation?

    init<Content: View>(navigation: SettingsNavigation? = nil,
                       @ViewBuilder content: @escaping @MainActor () -> Content) {
        self.navigation = navigation
        self.content = { AnyView(content()) }
        super.init(window: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func install() {}

    func show() {
        if window == nil {
            let hosting = NSHostingController(rootView: content())
            let window = NSWindow(contentViewController: hosting)
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.title = L10n.text("Brighten Settings")
            if let navigation {
                let toolbar = NSToolbar(identifier: "BrightenSettingsNavigation")
                toolbar.delegate = self
                toolbar.displayMode = .iconAndLabel
                toolbar.allowsUserCustomization = false
                window.toolbarStyle = .preference
                window.toolbar = toolbar
                toolbar.selectedItemIdentifier = .init(navigation.selection.rawValue)
                window.title = navigation.selection.title
            }
            window.isReleasedWhenClosed = false
            window.setContentSize(hosting.view.fittingSize)
            window.setFrameAutosaveName("BrightenSettings")
            if !window.setFrameUsingName("BrightenSettings") { window.center() }
            self.window = window
        }
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        SettingsPage.allCases.map { .init($0.rawValue) }
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarAllowedItemIdentifiers(toolbar)
    }

    func toolbarSelectableItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarAllowedItemIdentifiers(toolbar)
    }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier identifier: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        guard let page = SettingsPage(rawValue: identifier.rawValue) else { return nil }
        let item = NSToolbarItem(itemIdentifier: identifier)
        item.label = page.title
        item.paletteLabel = page.title
        item.image = NSImage(systemSymbolName: page.symbol, accessibilityDescription: page.title)
        item.target = self
        item.action = #selector(selectPage(_:))
        return item
    }

    @objc private func selectPage(_ sender: NSToolbarItem) {
        guard let page = SettingsPage(rawValue: sender.itemIdentifier.rawValue) else { return }
        navigation?.select(page)
        window?.toolbar?.selectedItemIdentifier = sender.itemIdentifier
        window?.title = page.title
    }
}
