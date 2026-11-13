import Foundation
import Testing
@testable import BrightenCore

struct BrightnessPipelineTests {
    private func output(_ level: Double, _ preferences: BrightnessPreferences = .init(),
                        hardware: Bool = true, native: Bool = false, hdr: Bool = false,
                        headroom: Double = 1) throws -> BrightnessOutput {
        try #require(BrightnessPipeline.output(
            level: level, preferences: preferences, hardwareAvailable: hardware,
            nativeDisplay: native, hdrBoostEnabled: hdr, headroom: headroom
        ))
    }

    @Test func defaultsUseOnlyHardwareAndNeverEnableSoftwareOrHDR() throws {
        let result = try output(0.5)
        #expect(result.hardwareLevel == 0.5)
        #expect(result.gammaFactor == nil && result.shadeOpacity == nil && result.edrFactor == nil)
        #expect(try output(1.5).hardwareLevel == 1)
        #expect(BrightnessPipeline.output(level: 0.5, preferences: .init(), hardwareAvailable: false,
                                         nativeDisplay: false) == nil)
    }

    @Test func curvesHaveAnInverseAndCannotProduceAnInvalidLevel() throws {
        var preferences = BrightnessPreferences()
        preferences.curve = 2
        #expect(try output(0.5, preferences).hardwareLevel == 0.25)
        #expect(BrightnessPipeline.logicalLevel(hardware: 0.25, preferences: preferences) == 0.5)
        preferences.curve = .nan
        #expect(try output(0.5, preferences).hardwareLevel == 0.5)
        #expect(BrightnessPipeline.output(level: .nan, preferences: preferences, hardwareAvailable: true,
                                         nativeDisplay: false) == nil)
    }

    @Test func lowRangeBlendsHardwareWithGammaAndPreservesASafetyFloor() throws {
        var preferences = BrightnessPreferences()
        preferences.softwareDimming = .gamma
        let low = try output(0.075, preferences)
        #expect(low.hardwareLevel == 0.075)
        #expect(low.gammaFactor == 0.5)
        #expect(try output(0, preferences).gammaFactor == 0.05)
        #expect(try output(0.15, preferences).gammaFactor == nil)
        #expect(try output(0.075, preferences, native: true).gammaFactor == nil)
    }

    @Test func explicitSoftwareFallbackCanUseGammaOrShadeWithoutHardware() throws {
        var preferences = BrightnessPreferences()
        preferences.softwareDimming = .gamma
        let gamma = try output(0.4, preferences, hardware: false)
        #expect(gamma.hardwareLevel == nil && gamma.gammaFactor == 0.4)
        preferences.softwareDimming = .shade
        let shade = try output(0, preferences, hardware: false)
        #expect(shade.hardwareLevel == nil && shade.gammaFactor == nil)
        #expect(shade.shadeOpacity == 0.95)
    }

    @Test func HDRUsesNativeEDROrExternalGammaAndNeverSendsDDCAboveOne() throws {
        let native = try output(1.5, native: true, hdr: true, headroom: 4)
        #expect(native.hardwareLevel == 1 && native.edrFactor == 2)
        #expect(native.gammaFactor == nil)
        let external = try output(2, hdr: true, headroom: 1.2)
        #expect(external.hardwareLevel == nil && external.edrFactor == nil)
        #expect(abs(try #require(external.gammaFactor) - pow(4, 1 / 2.2)) < 0.000001)
        #expect(try output(0.4, hdr: true).gammaFactor == 0.4)
        #expect(try output(1.1, native: true, hdr: true, headroom: 1).edrFactor == 1.12)
        let alreadyHDR = try #require(BrightnessPipeline.output(
            level: 0.4, preferences: .init(), hardwareAvailable: true,
            nativeDisplay: false, externalHDRActive: true
        ))
        #expect(alreadyHDR.hardwareLevel == nil && alreadyHDR.gammaFactor == 0.4)
    }

    @Test func directionalStepsSkipUnchangedHardwareButKeepSoftwareSteps() throws {
        let next = try #require(BrightnessPipeline.next(
            from: 0.06, direction: .up, hardwareMaximum: 100, preferences: .init(),
            hardwareAvailable: true, nativeDisplay: false
        ))
        #expect(next == 0.125)
        var preferences = BrightnessPreferences()
        preferences.softwareDimming = .gamma
        #expect(BrightnessPipeline.next(from: 0.01, direction: .up, fine: true,
            hardwareMaximum: 10, preferences: preferences, hardwareAvailable: true,
            nativeDisplay: false) == 1.0 / 64)
        #expect(BrightnessPipeline.next(from: 1, direction: .up, hardwareMaximum: 100,
            preferences: .init(), hardwareAvailable: true, nativeDisplay: true,
            hdrBoostEnabled: true, headroom: 4) == 1 + 1.0 / 16)
    }

    @Test func transitionsAreBoundedMonotonicAndEndAtTheExactTarget() {
        let rising = BrightnessTransition.samples(from: 0, to: 1.7)
        #expect(rising.count <= 4)
        #expect(rising == rising.sorted())
        #expect(rising.last == 1.7)
        let falling = BrightnessTransition.samples(from: 1, to: 0)
        #expect(falling == falling.sorted(by: >))
        #expect(falling.last == 0)
        #expect(BrightnessTransition.samples(from: .nan, to: 1).isEmpty)
    }

    @Test func followingAccumulatesSmallChangesAndDoesNotForgetABusyFollower() {
        var follow = BrightnessFollowState()
        #expect(follow.target(builtin: 0.5, external: 0.6, maximum: 1, canApply: true) == nil)
        #expect(follow.target(builtin: 0.51, external: 0.6, maximum: 1, canApply: true) == nil)
        #expect(follow.target(builtin: 0.52, external: 0.6, maximum: 1, canApply: false) == nil)
        let caughtUp = follow.target(builtin: 0.53, external: 0.6, maximum: 1, canApply: true)
        #expect(abs((caughtUp ?? 0) - 0.63) < 0.000001)
        follow.rebase(builtin: 0.53, external: 0.8)
        let afterManual = follow.target(builtin: 0.56, external: 0.8, maximum: 1, canApply: true)
        #expect(abs((afterManual ?? 0) - 0.83) < 0.000001)
    }
}
