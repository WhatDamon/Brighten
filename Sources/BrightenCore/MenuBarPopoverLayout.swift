import CoreGraphics

public enum MenuBarPopoverLayout {
    public static func maximumContentHeight(in visibleFrame: CGRect, below anchorFrame: CGRect) -> CGFloat {
        // Reserve space for the native popover's frame and the screen edge.
        max(1, min(visibleFrame.maxY, anchorFrame.minY) - visibleFrame.minY - 24)
    }
}
