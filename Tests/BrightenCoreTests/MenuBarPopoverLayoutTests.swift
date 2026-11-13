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

    @Test func panelUsesTheContentSizeDirectlyWithoutAnOuterContainerInset() {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 875)
        let icon = CGRect(x: 1000, y: 875, width: 24, height: 25)
        let frame = MenuBarPopoverLayout.frame(contentSize: CGSize(width: 300, height: 123),
                                               in: screen, below: icon)
        #expect(frame == CGRect(x: 862, y: 744, width: 300, height: 123))
    }

    @Test func panelClampsToEitherEdgeOnANegativeOriginScreen() {
        let screen = CGRect(x: -1920, y: 0, width: 1920, height: 1055)
        let size = CGSize(width: 300, height: 123)
        let left = MenuBarPopoverLayout.frame(contentSize: size, in: screen,
            below: CGRect(x: -1920, y: 1055, width: 24, height: 25))
        let right = MenuBarPopoverLayout.frame(contentSize: size, in: screen,
            below: CGRect(x: -24, y: 1055, width: 24, height: 25))
        #expect(left.minX == -1912)
        #expect(right.maxX == -8)
    }

    @Test func resizingKeepsTheTopEdgeUnderTheAnchorAndOversizedContentFitsOnScreen() {
        let screen = CGRect(x: 100, y: 982, width: 1440, height: 875)
        let icon = CGRect(x: 1200, y: 1857, width: 24, height: 25)
        let short = MenuBarPopoverLayout.frame(contentSize: CGSize(width: 300, height: 123),
                                               in: screen, below: icon)
        let tall = MenuBarPopoverLayout.frame(contentSize: CGSize(width: 300, height: 2000),
                                              in: screen, below: icon)
        #expect(short.maxY == 1849)
        #expect(tall.maxY == short.maxY)
        #expect(tall.minY == 998)
        #expect(tall.height == 851)
        #expect(screen.contains(tall))
    }
}
