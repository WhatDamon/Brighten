import Foundation
import CoreGraphics
import Testing
@testable import BrightenCore

struct OSDTests {
    @Test func tahoePlacementUsesItsOwnSizeAndTheTargetScreensMenuBar() {
        let frame = OSDLayout.frame(in: CGRect(x: -1920, y: 982, width: 1920, height: 1055),
                                    size: OSDLayout.tahoeSize)
        #expect(frame == CGRect(x: -320, y: 1959, width: 296, height: 64))
    }

    @Test func fullscreenWithTheMenuBarHiddenCentersBothHorizontalStylesOnTheDisplay() {
        let screen = CGRect(x: -1920, y: 982, width: 1920, height: 1080)
        // The Dock reduces the desktop work area asymmetrically. It should not shift the fullscreen OSD.
        let visible = CGRect(x: -1920, y: 982, width: 1840, height: 1055)
        for size in [OSDLayout.size, OSDLayout.tahoeSize] {
            let frame = OSDLayout.fullScreenFrame(in: screen, visibleFrame: visible,
                                                  safeAreaTop: 33, menuBarHeight: 0, size: size)
            #expect(frame.midX == -960)
            #expect(frame.maxY == 2015)
            #expect(frame.size == size)
        }
    }

    @Test func fullscreenWithARevealedMenuBarUsesTheRightCornerBelowIt() {
        let screen = CGRect(x: 0, y: -900, width: 1440, height: 900)
        let frame = OSDLayout.fullScreenFrame(in: screen, visibleFrame: screen,
                                              safeAreaTop: 0, menuBarHeight: 26, size: OSDLayout.size)
        #expect(frame == CGRect(x: 1108, y: -106, width: 308, height: 66))
    }

    @Test func centeredFullscreenPresentationScalesProportionallyOnSmallDisplays() {
        let screen = CGRect(x: -200, y: 0, width: 200, height: 95)
        let frame = OSDLayout.fullScreenFrame(in: screen, visibleFrame: screen,
                                              safeAreaTop: 25, menuBarHeight: 0, size: OSDLayout.tahoeSize)
        #expect(frame.midX == -100)
        #expect(frame.maxY == 56)
        #expect(screen.contains(frame))
        #expect(frame.width < OSDLayout.tahoeSize.width)
        #expect(abs(frame.width / frame.height - 296.0 / 64) < 0.000001)
    }

    @Test func traditionalFadeHoldsThenFadesLinearlyForSevenTenthsOfASecond() {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        let timeline = TraditionalOSDTimeline(presentedAt: start)
        #expect(timeline.alpha(at: start) == 1)
        #expect(timeline.alpha(at: start.addingTimeInterval(0.99)) == 1)
        #expect(abs(timeline.alpha(at: start.addingTimeInterval(1.35)) - 0.5) < 0.000001)
        #expect(timeline.alpha(at: start.addingTimeInterval(1.7)) == 0)
        #expect(timeline.alpha(at: start.addingTimeInterval(4)) == 0)
    }

    @Test func delayedTraditionalFadeCallbacksUseElapsedTimeAndNewPressRestoresFullAlpha() {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        let old = TraditionalOSDTimeline(presentedAt: start)
        let repeatedAt = start.addingTimeInterval(1.56)
        #expect(abs(old.alpha(at: repeatedAt) - 0.2) < 0.000001)
        let repeated = TraditionalOSDTimeline(presentedAt: repeatedAt)
        #expect(repeated.alpha(at: repeatedAt) == 1)
        #expect(repeated.alpha(at: old.endsAt) == 1)
        #expect(repeated.alpha(at: repeated.endsAt) == 0)
    }

    @Test func onlyShiftExtendsTheTraditionalHoldAndNeverTheFade() {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        let shifted = TraditionalOSDTimeline(presentedAt: start, modifierFlags: 0x20000)
        #expect(shifted.fadeStartsAt.timeIntervalSince(start) == 10)
        #expect(abs(shifted.endsAt.timeIntervalSince(shifted.fadeStartsAt) - 0.7) < 0.000001)
        // Device-specific low bits are ignored; additional independent modifiers are not.
        #expect(TraditionalOSDTimeline(presentedAt: start, modifierFlags: 0x20002).fadeStartsAt == shifted.fadeStartsAt)
        #expect(TraditionalOSDTimeline(presentedAt: start, modifierFlags: 0x60000).fadeStartsAt.timeIntervalSince(start) == 1)
        #expect(TraditionalOSDTimeline(presentedAt: start, modifierFlags: 0x800000).fadeStartsAt.timeIntervalSince(start) == 1)
    }

    @Test func traditionalGlassUsesTheTargetScreensLowerCenterIncludingNegativeOrigins() {
        let frame = OSDLayout.traditionalGlassFrame(in: CGRect(x: -1920, y: 0, width: 1920, height: 1000))
        #expect(frame == CGRect(x: -1060, y: 150, width: 200, height: 200))
        let stacked = OSDLayout.traditionalGlassFrame(in: CGRect(x: 100, y: 982, width: 1440, height: 875))
        #expect(stacked.midX == 820)
        #expect(stacked.midY == 1200.75)
    }

    @Test func traditionalGlassFitsWithinAnUnusuallySmallVisibleArea() {
        let visible = CGRect(x: 50, y: -100, width: 180, height: 160)
        let frame = OSDLayout.traditionalGlassFrame(in: visible)
        #expect(visible.contains(frame))
        #expect(frame.width == frame.height)
    }

    @Test func finiteBrightnessIsClampedToTheDisplayRange() {
        #expect(BrightnessLevel(-0.1)?.value == 0)
        #expect(BrightnessLevel(0.42)?.value == 0.42)
        #expect(BrightnessLevel(1.2)?.value == 1)
    }

    @Test func invalidBrightnessCannotReachTheRenderer() {
        #expect(BrightnessLevel(.nan) == nil)
        #expect(BrightnessLevel(.infinity) == nil)
        #expect(BrightnessLevel(-.infinity) == nil)
    }

    @Test func placementUsesTheTargetDisplayWithANegativeOrigin() {
        let visibleFrame = CGRect(x: -1920, y: 0, width: 1920, height: 1055)
        let frame = OSDLayout.frame(in: visibleFrame)
        #expect(frame == CGRect(x: -332, y: 975, width: 308, height: 66))
    }

    @Test func placementRespectsVerticallyStackedDisplaysAndTheMenuBar() {
        let visibleFrame = CGRect(x: 100, y: 982, width: 1440, height: 875)
        let frame = OSDLayout.frame(in: visibleFrame)
        #expect(frame == CGRect(x: 1208, y: 1777, width: 308, height: 66))
    }

    @Test func aNarrowScreenStillProducesAUsableWidth() {
        let visibleFrame = CGRect(x: 0, y: 0, width: 200, height: 900)
        let frame = OSDLayout.frame(in: visibleFrame)
        #expect(frame.width == 152)
        #expect(frame.maxX <= visibleFrame.maxX - 24)
    }

    @Test func compactHorizontalPresentationsKeepTheirContentProportions() {
        let visibleFrame = CGRect(x: -200, y: 50, width: 200, height: 100)
        for size in [OSDLayout.size, OSDLayout.tahoeSize] {
            let frame = OSDLayout.frame(in: visibleFrame, size: size)
            #expect(visibleFrame.contains(frame))
            #expect(abs(frame.width / frame.height - size.width / size.height) < 0.000001)
        }
        let shortFrame = OSDLayout.frame(in: CGRect(x: 0, y: 0, width: 900, height: 60))
        #expect(abs(shortFrame.width / shortFrame.height - 308.0 / 66) < 0.000001)
    }

    @Test func theLowBrightnessSymbolIncludesExactlyFiveSegments() throws {
        #expect(try #require(BrightnessLevel(0)).symbolName == "sun.min.fill")
        #expect(try #require(BrightnessLevel(5.0 / 16)).symbolName == "sun.min.fill")
        #expect(try #require(BrightnessLevel(6.0 / 16)).symbolName == "sun.max.fill")
    }

    @Test func reachingMaximumDoesNotTriggerTheLimitAnimation() throws {
        let previous = try #require(BrightnessLevel(15.0 / 16))
        let update = try #require(BrightnessUpdate(from: previous, requested: 1))
        #expect(update.level.value == 1)
        #expect(!update.isUpperLimitAttempt)
    }

    @Test func raisingAnAlreadyMaximumBrightnessTriggersTheLimitAnimation() throws {
        let previous = try #require(BrightnessLevel(1))
        let update = try #require(BrightnessUpdate(from: previous, requested: 1.0625))
        #expect(update.level.value == 1)
        #expect(update.isUpperLimitAttempt)
    }

    @Test func loweringBrightnessAndRepeatingTheSameValueDoNotBounce() throws {
        let previous = try #require(BrightnessLevel(1))
        #expect(try #require(BrightnessUpdate(from: previous, requested: 0.9375)).isUpperLimitAttempt == false)
        #expect(try #require(BrightnessUpdate(from: previous, requested: 1)).isUpperLimitAttempt == false)
        #expect(BrightnessUpdate(from: previous, requested: .nan) == nil)
    }

    @Test func hoverDuringFadeOutPreservesThePendingWindowCleanup() {
        #expect(OSDDismissalPolicy.action(
            isVisible: false, isHovered: true, isEditing: false
        ) == .preserve)
    }

    @Test func draggingAndHoveringKeepAVisibleOSDAlive() {
        #expect(OSDDismissalPolicy.action(
            isVisible: true, isHovered: true, isEditing: false
        ) == .cancel)
        #expect(OSDDismissalPolicy.action(
            isVisible: true, isHovered: false, isEditing: true
        ) == .cancel)
    }

    @Test func leavingTheOSDRearmsDismissal() {
        #expect(OSDDismissalPolicy.action(
            isVisible: true, isHovered: false, isEditing: false
        ) == .restart)
    }
}
