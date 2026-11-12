import CoreGraphics

public enum OSDLayout {
    public static let size = CGSize(width: 308, height: 66)

    public static func frame(in visibleFrame: CGRect, anchorX: CGFloat? = nil) -> CGRect {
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
