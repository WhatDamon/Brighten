import Testing
@testable import BrightenCore

struct DisplayEffectsHDRCalibrationTests {
    private func profile() throws -> DisplayTransferTable {
        try DisplayTransferTable(red: [0.01, 0.31, 0.91], green: [0.02, 0.4, 0.95], blue: [0.03, 0.51, 0.99])
    }

    @Test func verifiedModeReturnRestoresTheExactOriginalSDRProfile() throws {
        let baseline = try profile()
        let neutral = try DisplayTransferTable(red: [0, 1], green: [0, 1], blue: [0, 1])
        let calibration = DisplayEffectsHDRCalibration(uuid: "original", sdrBaseline: baseline, hdrNeutral: neutral)
        #expect(calibration.ownsBeforeModeReset(current: neutral, softwareOutput: nil))
        #expect(calibration.restorationTable(displayUUID: "original", hdrMode: false, current: neutral) == baseline)
        #expect(calibration.restorationTable(displayUUID: "original", hdrMode: true, current: neutral) == nil)
        #expect(calibration.restorationTable(displayUUID: "original", hdrMode: nil, current: neutral) == nil)
    }

    @Test func softwareGammaMustStillMatchBeforeCleanupAndNeutralAfterModeReset() throws {
        let neutral = try profile()
        let baseline = try neutral.scaled(by: 0.9)
        let applied = try neutral.scaled(by: 1.5)
        let other = try neutral.scaled(by: 0.5)
        let calibration = DisplayEffectsHDRCalibration(uuid: "original", sdrBaseline: baseline, hdrNeutral: neutral)
        #expect(calibration.ownsBeforeModeReset(current: applied, softwareOutput: applied))
        #expect(!calibration.ownsBeforeModeReset(current: other, softwareOutput: applied))
        #expect(!calibration.ownsBeforeModeReset(current: other, softwareOutput: nil))
        #expect(calibration.restorationTable(displayUUID: "original", hdrMode: false, current: other) == nil)
    }

    @Test func staleDisplayIdentityAndDifferentSampleCountsCannotReceiveTheSavedProfile() throws {
        let baseline = try profile()
        let neutral = try baseline.scaled(by: 0.8)
        let changedCount = try DisplayTransferTable(red: [0, 1], green: [0, 1], blue: [0, 1])
        let calibration = DisplayEffectsHDRCalibration(uuid: "original", sdrBaseline: baseline, hdrNeutral: neutral)
        #expect(calibration.restorationTable(displayUUID: "replacement", hdrMode: false, current: neutral) == nil)
        #expect(calibration.restorationTable(displayUUID: nil, hdrMode: false, current: neutral) == nil)
        #expect(calibration.restorationTable(displayUUID: "original", hdrMode: false, current: changedCount) == nil)
    }
}
