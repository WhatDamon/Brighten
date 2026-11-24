import CoreGraphics

public enum OSDLayout {
    public static let size = CGSize(width: 308, height: 66)
    public static let tahoeSize = CGSize(width: 296, height: 64)
    public static let traditionalSize = CGSize(width: 200, height: 200)

    public static func traditionalGlassFrame(in visibleFrame: CGRect) -> CGRect {
        let side = min(traditionalSize.width, max(1, min(visibleFrame.width, visibleFrame.height) - 32))
        let bottom = visibleFrame.minY + 16
        let top = max(bottom, visibleFrame.maxY - side - 16)
        return CGRect(x: visibleFrame.midX - side / 2,
                      y: min(top, max(bottom, visibleFrame.minY + visibleFrame.height / 4 - side / 2)),
                      width: side, height: side)
    }

    public static func frame(in visibleFrame: CGRect, size: CGSize = OSDLayout.size) -> CGRect {
        horizontalFrame(in: visibleFrame, size: size, centered: false)
    }

    public static func fullScreenFrame(in screenFrame: CGRect, visibleFrame: CGRect,
                                       safeAreaTop: CGFloat, menuBarHeight: CGFloat, size: CGSize) -> CGRect {
        // A revealed menu bar may overlay the full-screen app without reserving work area.
        let centered = menuBarHeight == 0
        let available = centered ? screenFrame : visibleFrame
        let top = min(available.maxY, screenFrame.maxY - max(safeAreaTop, menuBarHeight))
        let region = CGRect(x: available.minX, y: available.minY, width: available.width,
                            height: max(1, top - available.minY))
        return horizontalFrame(in: region, size: size, centered: centered)
    }

    private static func horizontalFrame(in visibleFrame: CGRect, size: CGSize, centered: Bool) -> CGRect {
        let scale = min(1, max(1, visibleFrame.width - 48) / size.width,
                        max(1, visibleFrame.height - 28) / size.height)
        let width = size.width * scale
        let height = size.height * scale
        return CGRect(
            x: centered ? visibleFrame.midX - width / 2 : visibleFrame.maxX - width - 24,
            y: visibleFrame.maxY - height - 14,
            width: width,
            height: height
        )
    }
}
