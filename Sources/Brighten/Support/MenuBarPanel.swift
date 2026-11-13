import AppKit

/// One native glass surface fills a transparent window. There is no popover
/// frame or chevron container behind the SwiftUI controls.
@MainActor
final class MenuBarPanel: NSPanel {
    var onDismiss: (@MainActor () -> Void)?

    init(contentController: NSViewController) {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 300, height: 240),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        title = "Brighten"
        isOpaque = false
        backgroundColor = .clear
        isReleasedWhenClosed = false
        isMovable = false
        hasShadow = true
        hidesOnDeactivate = false
        level = .popUpMenu
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .transient, .ignoresCycle]

        let glass = NSGlassEffectView(frame: contentView?.bounds ?? .zero)
        glass.style = .regular
        glass.cornerRadius = 18
        glass.autoresizingMask = [.width, .height]
        glass.contentView = contentController.view
        contentController.view.frame = glass.bounds
        contentController.view.autoresizingMask = [.width, .height]
        contentView = glass
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) { onDismiss?() }
}
