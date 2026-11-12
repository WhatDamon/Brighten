import CoreGraphics
import Testing
@testable import BrightenCore

struct OSDHoverGateTests {
    @Test func appearingBeneathAStationaryPointerDoesNotOpenTheSlider() {
        var gate = OSDHoverGate(pointerAtPresentation: CGPoint(x: 800, y: 900))
        let first = gate.update(isInside: true, pointer: CGPoint(x: 800, y: 900))
        let repeated = gate.update(isInside: true, pointer: CGPoint(x: 800, y: 900))
        let moved = gate.update(isInside: true, pointer: CGPoint(x: 801, y: 900))
        #expect(!first)
        #expect(!repeated)
        #expect(moved)
    }

    @Test func leavingAndReenteringAllowsThePointerToReturnToItsOriginalPosition() {
        var gate = OSDHoverGate(pointerAtPresentation: CGPoint(x: 800, y: 900))
        let entered = gate.update(isInside: true, pointer: CGPoint(x: 801, y: 900))
        let left = gate.update(isInside: false, pointer: CGPoint(x: 810, y: 950))
        let returned = gate.update(isInside: true, pointer: CGPoint(x: 800, y: 900))
        #expect(entered)
        #expect(!left)
        #expect(returned)
    }
}
