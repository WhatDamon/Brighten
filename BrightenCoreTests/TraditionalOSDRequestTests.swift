import Testing
@testable import BrightenCore

struct TraditionalOSDRequestTests {
    @Test func brightnessIsNormalizedWithEnoughPrecisionForFineStepsAndEDR() throws {
        let request = try #require(TraditionalOSDRequest(displayID: 42, value: 0.375))
        #expect(request.displayID == 42)
        #expect(request.filledChiclets == 3750)
        #expect(request.totalChiclets == 10_000)
        #expect(request.millisecondsUntilFade == 1000)
        #expect(TraditionalOSDRequest(displayID: 42, value: 1.5, maximum: 2)?.filledChiclets == 7500)
        #expect(TraditionalOSDRequest(displayID: 42, value: 1.0 / 64)?.filledChiclets == 156)
    }

    @Test func invalidNumbersAreRejectedAndLimitsCannotOverflowTheXPCArguments() {
        #expect(TraditionalOSDRequest(displayID: 1, value: .nan) == nil)
        #expect(TraditionalOSDRequest(displayID: 1, value: .infinity) == nil)
        #expect(TraditionalOSDRequest(displayID: 1, value: 1, maximum: 0) == nil)
        #expect(TraditionalOSDRequest(displayID: 1, value: 1, maximum: .infinity) == nil)
        #expect(TraditionalOSDRequest(displayID: 1, value: -1)?.filledChiclets == 0)
        #expect(TraditionalOSDRequest(displayID: 1, value: 3, maximum: 2)?.filledChiclets == 10_000)
        #expect(TraditionalOSDRequest(displayID: 1, value: 1e300, maximum: 1e300)?.filledChiclets == 10_000)
    }
}
