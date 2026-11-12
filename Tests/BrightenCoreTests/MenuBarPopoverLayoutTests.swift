import CoreGraphics
import Testing
@testable import BrightenCore

struct MenuBarPopoverLayoutTests {
    @Test func contentFitsBelowTheClickedIconOnANegativeOriginDisplay() {
        let screen = CGRect(x: -1920, y: 0, width: 1920, height: 1055)
        let icon = CGRect(x: -40, y: 1055, width: 24, height: 25)
        #expect(MenuBarPopoverLayout.maximumContentHeight(in: screen, below: icon) == 1031)
    }

    @Test func verticallyStackedDisplaysUseTheirOwnVisibleBottomEdge() {
        let screen = CGRect(x: 100, y: 982, width: 1440, height: 875)
        let icon = CGRect(x: 1200, y: 1857, width: 24, height: 25)
        #expect(MenuBarPopoverLayout.maximumContentHeight(in: screen, below: icon) == 851)
    }

    @Test func anAutoHiddenMenuBarReservesSpaceBelowTheActualIcon() {
        let screen = CGRect(x: 0, y: -900, width: 1440, height: 900)
        let icon = CGRect(x: 1100, y: -24, width: 24, height: 24)
        #expect(MenuBarPopoverLayout.maximumContentHeight(in: screen, below: icon) == 852)
    }

    @Test func aTemporarilyUnavailableScreenNeverProducesANegativeHeight() {
        #expect(MenuBarPopoverLayout.maximumContentHeight(in: .zero, below: .zero) == 1)
    }
}
