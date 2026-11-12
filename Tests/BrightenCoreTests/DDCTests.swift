import Foundation
import Testing
@testable import BrightenCore

struct DDCTests {
    private let at100: [UInt8] = [0x6e, 0x88, 0x02, 0x00, 0x10, 0x00, 0x00, 0x64, 0x00, 0x64, 0xa4]
    private let at99: [UInt8] = [0x6e, 0x88, 0x02, 0x00, 0x10, 0x00, 0x00, 0x64, 0x00, 0x63, 0xa3]
    private let staleVolume: [UInt8] = [0x6e, 0x88, 0x02, 0x00, 0x62, 0x00, 0x00, 0x64, 0x00, 0x32, 0x80]

    @Test func getAndSetPacketsMatchTheIOAVWireFormat() {
        #expect(DDCPacket.getBrightness == [0x82, 0x01, 0x10, 0xfd])
        #expect(DDCPacket.setBrightness(50) == [0x84, 0x03, 0x10, 0x00, 0x32, 0x9a])
        #expect(DDCPacket.setBrightness(257) == [0x84, 0x03, 0x10, 0x01, 0x01, 0xa8])
    }

    @Test func brightnessRepliesDecodeMultiByteValuesAndNon100Ranges() throws {
        let bytes: [UInt8] = [0x6e, 0x88, 0x02, 0x00, 0x10, 0x00, 0x01, 0x2c, 0x01, 0x01, 0x89]
        let reading = try DDCPacket.decodeBrightness(bytes)
        #expect(reading.current == 257)
        #expect(reading.maximum == 300)
        #expect(try reading.rawValue(for: 0.5) == 150)
        #expect(try reading.rawValue(for: -1) == 0)
        #expect(try reading.rawValue(for: 2) == 300)
        #expect(throws: DDCError.invalidLevel) { try reading.rawValue(for: .nan) }
    }

    @Test func checksumAloneCannotValidateAReplyForAnotherVCP() {
        #expect(throws: DDCError.unexpectedVCP(0x62)) { try DDCPacket.decodeBrightness(staleVolume) }
        var badChecksum = at100
        badChecksum[10] = 0
        #expect(throws: DDCError.checksumMismatch) { try DDCPacket.decodeBrightness(badChecksum) }
        #expect(throws: DDCError.invalidReply) { try DDCPacket.decodeBrightness([0x6e, 0x80, 0xbe]) }
    }

    @Test func unsupportedAndImpossibleReadingsAreRejected() {
        #expect(throws: DDCError.unsupportedVCP) {
            try DDCPacket.decodeBrightness([0x6e, 0x88, 0x02, 0x01, 0x10, 0, 0, 100, 0, 100, 0xa5])
        }
        #expect(throws: DDCError.invalidRange) {
            try DDCPacket.decodeBrightness([0x6e, 0x88, 0x02, 0, 0x10, 0, 0, 0, 0, 0, 0xa4])
        }
        #expect(throws: DDCError.invalidRange) {
            try DDCPacket.decodeBrightness([0x6e, 0x88, 0x02, 0, 0x10, 0, 0, 100, 0, 101, 0xa5])
        }
    }

    @Test func channelRetriesAStaleReplyInsteadOfReportingVolumeAsBrightness() throws {
        let transport = FixtureTransport(replies: [staleVolume, at100])
        let reading = try DDCChannel(transport: transport).readBrightness()
        #expect(reading.current == 100)
        #expect(reading.maximum == 100)
        #expect(transport.packets == [[0x82, 0x01, 0x10, 0xfd], [0x82, 0x01, 0x10, 0xfd]])
    }

    @Test func writesWaitForTheRequestedValueToBeReadBack() throws {
        let transport = FixtureTransport(replies: [at100, at99])
        let reading = try DDCChannel(transport: transport).writeBrightness(0.99, maximum: 100)
        #expect(reading.current == 99)
        #expect(transport.packets.first == [0x84, 0x03, 0x10, 0, 99, 0xcb])
    }

    @Test func aSuccessfulTransportWriteCannotHideAFailedHardwareWrite() {
        let transport = FixtureTransport(replies: [at100, at100, at100])
        #expect(throws: DDCError.verificationFailed(expected: 99, actual: 100)) {
            try DDCChannel(transport: transport).writeBrightness(0.99, maximum: 100)
        }
    }

    @Test func transientSetFailuresAreRetriedBeforeExactReadback() throws {
        let transport = FixtureTransport(replies: [at99], writeErrors: [
            DDCError.transportFailure(-1), DDCError.transportFailure(-2)
        ])
        let reading = try DDCChannel(transport: transport).writeBrightness(0.99, maximum: 100)
        #expect(reading.current == 99)
        #expect(transport.packets.filter { $0[1] == 0x03 }.count == 3)
    }

    @Test func exhaustedSetRetriesDoNotPoisonTheNextTarget() throws {
        let transport = FixtureTransport(replies: [at100], writeErrors: Array(
            repeating: DDCError.transportFailure(-1), count: 3
        ))
        let channel = DDCChannel(transport: transport)
        #expect(throws: DDCError.transportFailure(-1)) {
            try channel.writeBrightness(0.99, maximum: 100)
        }
        #expect(transport.packets.count == 3)
        #expect(try channel.writeBrightness(1, maximum: 100).current == 100)
    }

    @Test func invalidAndUnsupportedRequestsAreNeverRetried() {
        let invalid = FixtureTransport(replies: [])
        #expect(throws: DDCError.invalidLevel) {
            try DDCChannel(transport: invalid).writeBrightness(.nan, maximum: 100)
        }
        #expect(invalid.packets.isEmpty)
        let unsupported = FixtureTransport(replies: [], writeErrors: [DDCError.unsupportedVCP])
        #expect(throws: DDCError.unsupportedVCP) {
            try DDCChannel(transport: unsupported).writeBrightness(0.99, maximum: 100)
        }
        #expect(unsupported.packets.count == 1)
    }

    @Test func cancellationBetweenAttemptsStopsSetAndGetRetries() {
        for isWrite in [true, false] {
            let transport = FixtureTransport(replies: [], writeErrors: [DDCError.transportFailure(-1)])
            var cancelled = false
            transport.onRetry = { cancelled = true }
            let channel = DDCChannel(transport: transport, checkCancellation: {
                if cancelled { throw CancellationError() }
            })
            #expect(throws: CancellationError.self) {
                if isWrite { _ = try channel.writeBrightness(0.99, maximum: 100) }
                else { _ = try channel.readBrightness() }
            }
            #expect(transport.packets.count == 1)
        }
    }

    @Test(arguments: [false, true])
    func aSlowFailedDriverCallStopsFurtherAttempts(isWrite: Bool) {
        let transport = FixtureTransport(replies: [], writeErrors: [DDCError.transportFailure(-1)])
        transport.beforeWrite = { Thread.sleep(forTimeInterval: 3.01) }
        let channel = DDCChannel(transport: transport)
        #expect(throws: DDCError.transportFailure(-1)) {
            if isWrite { _ = try channel.writeBrightness(0.99, maximum: 100) }
            else { _ = try channel.readBrightness() }
        }
        #expect(transport.packets.count == 1)
    }

    @Test func matchingNeverFallsBackToAnotherDisplayOrAnAmbiguousService() {
        let a = DDCServiceIdentity(registryID: 1, framebufferPath: "port-a", vendor: 1715, product: 43545)
        let b = DDCServiceIdentity(registryID: 2, framebufferPath: "port-b", vendor: 1715, product: 43545)
        #expect(DDCServiceMatcher.match(path: "port-a", vendor: 1715, product: 43545, services: [a, b])?.registryID == 1)
        #expect(DDCServiceMatcher.match(path: "port-c", vendor: 1715, product: 43545, services: [a, b]) == nil)
        #expect(DDCServiceMatcher.match(path: "port-a", vendor: 1552, product: 43545, services: [a]) == nil)
        let duplicate = DDCServiceIdentity(registryID: 3, framebufferPath: "port-a", vendor: 1715, product: 43545)
        #expect(DDCServiceMatcher.match(path: "port-a", vendor: 1715, product: 43545, services: [a, duplicate]) == nil)
        #expect(DDCServiceMatcher.match(path: "", vendor: 1715, product: 43545, services: [a]) == nil)
        let missingVendor = DDCServiceIdentity(registryID: 4, framebufferPath: "port-a", vendor: nil, product: 43545)
        let missingProduct = DDCServiceIdentity(registryID: 5, framebufferPath: "port-a", vendor: 1715, product: nil)
        #expect(DDCServiceMatcher.match(path: "port-a", vendor: 1715, product: 43545, services: [missingVendor]) == nil)
        #expect(DDCServiceMatcher.match(path: "port-a", vendor: 1715, product: 43545, services: [missingProduct]) == nil)
    }
}

private final class FixtureTransport: DDCByteTransport {
    private var replies: [[UInt8]]
    private var writeErrors: [DDCError]
    var onRetry: () -> Void = {}
    var beforeWrite: () -> Void = {}
    private(set) var packets: [[UInt8]] = []

    init(replies: [[UInt8]], writeErrors: [DDCError] = []) {
        self.replies = replies
        self.writeErrors = writeErrors
    }

    func write(_ packet: [UInt8]) throws {
        beforeWrite()
        packets.append(packet)
        if !writeErrors.isEmpty { throw writeErrors.removeFirst() }
    }

    func read() throws -> [UInt8] {
        guard !replies.isEmpty else { throw DDCError.invalidReply }
        return replies.removeFirst()
    }

    func waitBeforeRetry() { onRetry() }
}
