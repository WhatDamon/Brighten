import CoreGraphics

public enum MenuBarPopoverLayout {
    public static func frame(contentSize: CGSize, in visibleFrame: CGRect, below anchorFrame: CGRect) -> CGRect {
        let width = min(max(1, contentSize.width), max(1, visibleFrame.width - 16))
        let height = min(max(1, contentSize.height), maximumContentHeight(in: visibleFrame, below: anchorFrame))
        let minX = visibleFrame.minX + 8
        let maxX = max(minX, visibleFrame.maxX - width - 8)
        return CGRect(
            x: min(maxX, max(minX, anchorFrame.midX - width / 2)),
            y: min(visibleFrame.maxY, anchorFrame.minY) - 8 - height,
            width: width,
            height: height
        )
    }

    public static func maximumContentHeight(in visibleFrame: CGRect, below anchorFrame: CGRect) -> CGFloat {
        // Reserve space for the native popover's frame and the screen edge.
        max(1, min(visibleFrame.maxY, anchorFrame.minY) - visibleFrame.minY - 24)
    }
}
