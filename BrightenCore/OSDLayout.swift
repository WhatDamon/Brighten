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

    public static func frame(in visibleFrame: CGRect, anchorX: CGFloat? = nil,
                             size: CGSize = OSDLayout.size) -> CGRect {
        let width = min(size.width, max(1, visibleFrame.width - 48))
        let height = min(size.height, max(1, visibleFrame.height - 28))
        let minX = visibleFrame.minX + 24
        let maxX = visibleFrame.maxX - width - 24
        let preferredX = anchorX.map { $0 - width / 2 } ?? maxX
        return CGRect(
            x: min(maxX, max(minX, preferredX)),
            y: visibleFrame.maxY - height - 14,
            width: width,
            height: height
        )
    }
}
