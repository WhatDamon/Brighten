import Testing
@testable import BrightenCore

struct DisplayTransferTableTests {
    @Test func neutralPreservesTheActualProfileAndSampleCount() throws {
        let profile = try DisplayTransferTable(red: [0.01, 0.2, 0.81], green: [0, 0.31, 0.9], blue: [0.02, 0.4, 1.1])
        #expect(try profile.scaled(by: 1) == profile)
        #expect(profile.sampleCount == 3)
    }

    @Test func scalingPreservesChannelShapeAndAllowsHDRValues() throws {
        let profile = try DisplayTransferTable(red: [0, 0.2, 0.8], green: [0, 0.3, 0.9], blue: [0, 0.4, 1])
        let dimmed = try profile.scaled(by: 0.5)
        #expect(dimmed.red == [0, 0.1, 0.4])
        #expect(dimmed.green == [0, 0.15, 0.45])
        #expect(dimmed.blue == [0, 0.2, 0.5])
        let boosted = try profile.scaled(by: 1.88)
        #expect(abs(try #require(boosted.blue.last) - 1.88) < 0.00001)
        #expect(profile.blue == [0, 0.4, 1])
    }

    @Test func invalidTablesAndFactorsAreRejected() throws {
        #expect(throws: DisplayTransferTable.Error.invalidSampleCount) { try DisplayTransferTable(red: [], green: [], blue: []) }
        #expect(throws: DisplayTransferTable.Error.invalidSampleCount) { try DisplayTransferTable(red: [0, 1], green: [0], blue: [0, 1]) }
        #expect(throws: DisplayTransferTable.Error.nonfiniteValue) { try DisplayTransferTable(red: [0, .nan], green: [0, 1], blue: [0, 1]) }
        let table = try DisplayTransferTable(red: [0, 1], green: [0, 1], blue: [0, 1])
        for factor in [Double.nan, .infinity, -.infinity, -1] {
            #expect(throws: DisplayTransferTable.Error.invalidFactor) { try table.scaled(by: factor) }
        }
        #expect(throws: DisplayTransferTable.Error.nonfiniteValue) { try table.scaled(by: Double.greatestFiniteMagnitude) }
    }

    @Test func approximateComparisonDetectsOtherWritersAndCountChanges() throws {
        let baseline = try DisplayTransferTable(red: [0, 0.8], green: [0, 0.9], blue: [0, 1])
        let rounding = try DisplayTransferTable(red: [0, 0.80001], green: [0, 0.90001], blue: [0, 1])
        let replacement = try DisplayTransferTable(red: [0, 1], green: [0, 1], blue: [0, 1])
        let differentCount = try DisplayTransferTable(red: [0, 0.4, 0.8], green: [0, 0.4, 0.9], blue: [0, 0.4, 1])
        #expect(baseline.isApproximatelyEqual(to: rounding))
        #expect(!baseline.isApproximatelyEqual(to: replacement))
        #expect(!baseline.isApproximatelyEqual(to: differentCount))
        #expect(!baseline.isApproximatelyEqual(to: baseline, tolerance: .nan))
    }

    @Test func knownSDRClippingIsDistinguishableFromAnUnrelatedProfile() throws {
        let requested = try DisplayTransferTable(red: [0.02, 0.8, 1.6], green: [0.04, 0.9, 1.8], blue: [0.06, 1, 2])
        let clipped = requested.clampedToSDR()
        #expect(clipped.red == [0.02, 0.8, 1])
        #expect(clipped.green == [0.04, 0.9, 1])
        #expect(clipped.blue == [0.06, 1, 1])
        #expect(clipped.sampleCount == requested.sampleCount)
        let other = try DisplayTransferTable(red: [0, 0.5, 1], green: [0, 0.5, 1], blue: [0, 0.5, 1])
        #expect(!clipped.isApproximatelyEqual(to: other))
        #expect(requested.red.last == 1.6)
    }
}
