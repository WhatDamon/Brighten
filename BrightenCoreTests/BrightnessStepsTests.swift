import Testing
@testable import BrightenCore

struct BrightnessStepsTests {
    @Test func sixteenPressesVisitTheSameStopsInBothDirectionsDespiteIntegerRounding() throws {
        let range = try DDCBrightnessReading(current: 0, maximum: 100)
        var level = 0.0
        var ascending: [UInt16] = []
        for _ in 0..<16 {
            let requested = try #require(BrightnessSteps.next(from: level, direction: .up, maximum: 100))
            let raw = try range.rawValue(for: requested)
            ascending.append(raw)
            level = Double(raw) / 100
        }
        #expect(ascending == [6, 13, 19, 25, 31, 38, 44, 50, 56, 63, 69, 75, 81, 88, 94, 100])
        var descending: [UInt16] = []
        for _ in 0..<16 {
            let requested = try #require(BrightnessSteps.next(from: level, direction: .down, maximum: 100))
            let raw = try range.rawValue(for: requested)
            descending.append(raw)
            level = Double(raw) / 100
        }
        #expect(descending == [94, 88, 81, 75, 69, 63, 56, 50, 44, 38, 31, 25, 19, 13, 6, 0])
    }

    @Test func roundedHardwareStopsCannotStallTheNextPress() throws {
        let range = try DDCBrightnessReading(current: 6, maximum: 100)
        let up = try #require(BrightnessSteps.next(from: 0.06, direction: .up, maximum: 100))
        let down = try #require(BrightnessSteps.next(from: 0.13, direction: .down, maximum: 100))
        #expect(try range.rawValue(for: up) == 13)
        #expect(try range.rawValue(for: down) == 6)
        let coarse = try #require(BrightnessSteps.next(from: 0.1, direction: .up, fine: true, maximum: 10))
        #expect(coarse == 0.15625)
    }

    @Test func fineStepsUseQuarterStopsWithoutChangingContinuousSliderInput() throws {
        #expect(BrightnessSteps.next(from: 0.5, direction: .up, fine: true, maximum: 10_000) == 0.515625)
        #expect(BrightnessSteps.next(from: 0.5, direction: .down, fine: true, maximum: 10_000) == 0.484375)
        #expect(BrightnessSteps.next(from: 0.51, direction: .down, maximum: 10_000) == 0.5)
        #expect(BrightnessSteps.next(from: 0.51, direction: .up, maximum: 10_000) == 0.5625)
    }

    @Test func maximumAttemptsStayDistinguishableFromReachingMaximum() {
        #expect(BrightnessSteps.next(from: 1, direction: .up, maximum: 100) == 1.0625)
        #expect(BrightnessSteps.next(from: 1, direction: .up, fine: true, maximum: 100) == 1.015625)
        #expect(BrightnessSteps.next(from: 0, direction: .down, maximum: 100) == 0)
        #expect(BrightnessSteps.next(from: .nan, direction: .up, maximum: 100) == nil)
        #expect(BrightnessSteps.next(from: 0.5, direction: .up, maximum: 0) == nil)
    }
}
