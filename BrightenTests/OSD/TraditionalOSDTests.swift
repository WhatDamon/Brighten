import BrightenCore
import Foundation
import Testing
@testable import BrightenUI

@MainActor
struct TraditionalOSDTests {
    @Test func classicTransportSendsAndHidesThroughARealXPCProxy() async throws {
        let listener = ClassicXPCListener()
        defer { listener.invalidate() }
        let osd = TraditionalOSD(makeConnection: { NSXPCConnection(listenerEndpoint: listener.listener.endpoint) })
        var failures = 0
        let request = try #require(TraditionalOSDRequest(displayID: 42, value: 0.5625))
        osd.show(request) { failures += 1 }
        osd.show(request) { failures += 1 }
        osd.hide(displayID: 42)
        let deadline = ContinuousClock.now.advanced(by: .seconds(3))
        while listener.recorder.hidden.isEmpty, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(listener.recorder.filled == [5625, 5625])
        #expect(listener.recorder.hidden == [42])
        #expect(listener.connectionCount == 1)
        #expect(failures == 0)
    }

    @Test func classicTransportReportsUnavailableServiceWithoutCrashing() async throws {
        let name = "org.damon233.brighten.missing-osd.\(UUID())"
        let osd = TraditionalOSD(makeConnection: { NSXPCConnection(machServiceName: name, options: []) })
        var failures = 0
        osd.show(try #require(TraditionalOSDRequest(displayID: 42, value: 0.5))) { failures += 1 }
        let deadline = ContinuousClock.now.advanced(by: .seconds(3))
        while failures == 0, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(failures == 1)
        osd.hide(displayID: 42)
    }

}

private final class ClassicXPCRecorder: NSObject, OSDUIHelperProtocol, @unchecked Sendable {
    private let lock = NSLock()
    private var filledStorage: [UInt32] = []
    private var hiddenStorage: [UInt32] = []
    var filled: [UInt32] { lock.withLock { filledStorage } }
    var hidden: [UInt32] { lock.withLock { hiddenStorage } }

    func showImage(_ image: Int64, onDisplayID displayID: UInt32, priority: UInt32,
                   msecUntilFade: UInt32, filledChiclets: UInt32, totalChiclets: UInt32, locked: Bool) {
        lock.withLock { filledStorage.append(filledChiclets) }
    }
    func fadeClassicImage(onDisplay displayID: UInt32) {
        lock.withLock { hiddenStorage.append(displayID) }
    }
}

private final class ClassicXPCListener: NSObject, NSXPCListenerDelegate, @unchecked Sendable {
    let listener = NSXPCListener.anonymous()
    let recorder = ClassicXPCRecorder()
    private let lock = NSLock()
    private var connections: [NSXPCConnection] = []
    var connectionCount: Int { lock.withLock { connections.count } }

    override init() {
        super.init()
        listener.delegate = self
        listener.resume()
    }

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        connection.exportedInterface = NSXPCInterface(with: OSDUIHelperProtocol.self)
        connection.exportedObject = recorder
        lock.withLock { connections.append(connection) }
        connection.resume()
        return true
    }

    func invalidate() {
        listener.invalidate()
        lock.withLock { connections }.forEach { $0.invalidate() }
    }
}
