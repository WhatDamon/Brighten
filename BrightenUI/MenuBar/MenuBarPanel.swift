import AppKit

/// One native material fills the window, with Liquid Glass on macOS 26 and
/// a visual effect background on earlier systems.
@MainActor
final class MenuBarPanel: NSPanel {
    var onDismiss: (@MainActor () -> Void)?

    init(contentController: NSViewController,
         usesLiquidGlass: Bool = OSDAppearancePreferences.systemSupportsLiquidGlass) {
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

        let surface: NSView
        if #available(macOS 26.0, *), usesLiquidGlass {
            let glass = NSGlassEffectView(frame: contentView?.bounds ?? .zero)
            glass.style = .regular
            glass.cornerRadius = 18
            glass.contentView = contentController.view
            surface = glass
        } else {
            let material = NSVisualEffectView(frame: contentView?.bounds ?? .zero)
            material.material = .popover
            material.blendingMode = .behindWindow
            material.state = .active
            material.wantsLayer = true
            material.layer?.cornerRadius = 18
            material.layer?.masksToBounds = true
            material.addSubview(contentController.view)
            surface = material
        }
        surface.autoresizingMask = [.width, .height]
        contentController.view.frame = surface.bounds
        contentController.view.autoresizingMask = [.width, .height]
        contentView = surface
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) { onDismiss?() }
}
