import CoreGraphics
import Observation

@MainActor
@Observable
final class MenuBarPopoverState {
    var width: CGFloat = 300
    var maximumHeight: CGFloat = 600
}
