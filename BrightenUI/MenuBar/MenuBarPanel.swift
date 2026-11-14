import AppKit

/// One native material fills the window, with Liquid Glass on macOS 26 and
/// a visual effect background on earlier systems.
@MainActor
final class MenuBarPanel: NSPanel {
    var onDismiss: (@MainActor () -> Void)?
    private static let cornerRadius: CGFloat = 18
    private static let materialMask: NSImage = {
        let radius = cornerRadius
        let size = NSSize(width: radius * 2 + 1, height: radius * 2 + 1)
        let image = NSImage(size: size, flipped: false) { rect in
            NSColor.white.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        image.resizingMode = .stretch
        return image
    }()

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
            glass.cornerRadius = Self.cornerRadius
            glass.contentView = contentController.view
            surface = glass
        } else {
            let material = NSVisualEffectView(frame: contentView?.bounds ?? .zero)
            material.material = .popover
            material.blendingMode = .behindWindow
            material.state = .active
            material.wantsLayer = true
            material.layer?.cornerRadius = Self.cornerRadius
            material.layer?.masksToBounds = true
            // Layer clipping only clips the controls. The behind-window
            // material and its window shadow need the effect view's mask too.
            material.maskImage = Self.materialMask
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
