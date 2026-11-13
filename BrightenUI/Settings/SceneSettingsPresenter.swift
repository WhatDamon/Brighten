import AppKit
import SwiftUI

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
