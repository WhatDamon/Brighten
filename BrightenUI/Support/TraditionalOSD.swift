// Adapted from MonitorControl's TraditionalOSD and OSDUIHelperProtocol
// (7cfe64500d19cbbcbf82121a91c826f658a403bd), MIT License.
// Copyright © MonitorControl. @victorchabbert, @JoniVR, @theOneyouseek,
// @waydabber and others. See LICENSE-THIRD-PARTY.
import BrightenCore
import Foundation
import OSLog

/// These Objective-C selectors and argument widths match the system helper.
/// This is the legacy OSD service, not Control Center's modern banner service.
/// Keep the protocol module-visible: private Objective-C protocol existential
/// metadata can resolve to nil when this cast runs from the dynamic framework.
@objc(OSDUIHelperProtocol)
protocol OSDUIHelperProtocol: NSObjectProtocol {
    @objc(showImage:onDisplayID:priority:msecUntilFade:filledChiclets:totalChiclets:locked:)
    func showImage(_ image: Int64, onDisplayID displayID: UInt32, priority: UInt32,
                   msecUntilFade: UInt32, filledChiclets: UInt32, totalChiclets: UInt32, locked: Bool)
    @objc(fadeClassicImageOnDisplay:)
    func fadeClassicImage(onDisplay displayID: UInt32)
}

@MainActor
protocol TraditionalOSDDisplaying: AnyObject {
    func show(_ request: TraditionalOSDRequest, onFailure: @escaping @MainActor @Sendable () -> Void)
    func hide(displayID: UInt32)
}

@MainActor
final class TraditionalOSD: TraditionalOSDDisplaying {
    private var connection: NSXPCConnection?
    private var onFailure: (@MainActor @Sendable () -> Void)?
    private let makeConnection: @MainActor () -> NSXPCConnection
    private let logger = Logger(subsystem: "org.damon233.brighten", category: "TraditionalOSD")

    init(makeConnection: @escaping @MainActor () -> NSXPCConnection = {
        NSXPCConnection(machServiceName: "com.apple.OSDUIHelper", options: [])
    }) {
        self.makeConnection = makeConnection
    }

    isolated deinit { reset() }

    func show(_ request: TraditionalOSDRequest, onFailure: @escaping @MainActor @Sendable () -> Void) {
        self.onFailure = onFailure
        let connection = connect()
        guard let helper = proxy(connection) else { fail(connection); return }
        helper.showImage(1, onDisplayID: request.displayID, priority: 0x1F4,
                         msecUntilFade: request.millisecondsUntilFade,
                         filledChiclets: request.filledChiclets,
                         totalChiclets: request.totalChiclets, locked: false)
    }

    func hide(displayID: UInt32) {
        onFailure = nil
        guard let connection else { return }
        proxy(connection)?.fadeClassicImage(onDisplay: displayID)
    }

    private func connect() -> NSXPCConnection {
        if let connection { return connection }
        let connection = makeConnection()
        connection.remoteObjectInterface = NSXPCInterface(with: OSDUIHelperProtocol.self)
        connection.interruptionHandler = { [weak self, weak connection] in
            Task { @MainActor in
                guard let connection else { return }
                self?.fail(connection)
            }
        }
        connection.invalidationHandler = { [weak self, weak connection] in
            Task { @MainActor in
                guard let connection else { return }
                self?.fail(connection)
            }
        }
        self.connection = connection
        connection.resume()
        return connection
    }

    private func proxy(_ connection: NSXPCConnection) -> (any OSDUIHelperProtocol)? {
        let rawProxy = connection.remoteObjectProxyWithErrorHandler { [weak self, weak connection] error in
            let message = error.localizedDescription
            Task { @MainActor in
                guard let self, let connection else { return }
                self.logger.error("Traditional OSD XPC error: \(message, privacy: .public)")
                self.fail(connection)
            }
        }
        return rawProxy as? any OSDUIHelperProtocol
    }

    private func fail(_ failedConnection: NSXPCConnection) {
        guard connection === failedConnection else { return }
        let failure = onFailure
        reset()
        failure?()
    }

    private func reset() {
        connection?.interruptionHandler = nil
        connection?.invalidationHandler = nil
        connection?.invalidate()
        connection = nil
        onFailure = nil
    }
}
