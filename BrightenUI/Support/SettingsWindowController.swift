import AppKit
import BrightenCore
import SwiftUI

@MainActor
protocol SettingsPresenting: AnyObject {
    func install()
    func show()
}

/// Retains the existing native Settings scene on systems that can host it.
@available(macOS 26.0, *)
@MainActor
final class SceneSettingsPresenter<Content: Scene>: SettingsPresenting {
    private let representation: NSHostingSceneRepresentation<Content>

    init(scene: Content) {
        representation = NSHostingSceneRepresentation { scene }
    }

    func install() { NSApp.addSceneRepresentation(representation) }
    func show() { representation.environment.openSettings() }
}

/// Older systems host the same SwiftUI settings in one lazily created window.
@MainActor
final class SettingsWindowController: NSWindowController, SettingsPresenting {
    private let content: @MainActor () -> AnyView

    init<Content: View>(@ViewBuilder content: @escaping @MainActor () -> Content) {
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
            window.isReleasedWhenClosed = false
            window.setContentSize(hosting.view.fittingSize)
            window.setFrameAutosaveName("BrightenSettings")
            if !window.setFrameUsingName("BrightenSettings") { window.center() }
            self.window = window
        }
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
    }
}
