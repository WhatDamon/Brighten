import CoreGraphics

/// SystemBannerWindow ignores the pointer position recorded before presentation.
/// Once the pointer moves, normal enter/leave behavior resumes for this banner.
public struct OSDHoverGate {
    private let initialPointer: CGPoint
    private var hasMoved = false

    public init(pointerAtPresentation: CGPoint) { initialPointer = pointerAtPresentation }

    public mutating func update(isInside: Bool, pointer: CGPoint) -> Bool {
        hasMoved = hasMoved || pointer != initialPointer
        return isInside && hasMoved
    }
}
