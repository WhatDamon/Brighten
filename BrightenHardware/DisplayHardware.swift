import BrightenCore
import CoreGraphics
import Foundation

/// The queue exclusively owns every native handle and pairs each DDC request
/// with its reply. No native objects escape onto the main actor.
public final class DisplayHardware: @unchecked Sendable {
    private let queue = HardwareQueue()
    private let symbols = NativeSymbols()
    private var connections: [UInt32: Connection] = [:]

    private struct Connection {
        let path: String
        let vendor: UInt32
        let product: UInt32
        let serial: UInt32
        let transport: IOAVTransport?
        var reading: DDCBrightnessReading
    }

    public init() {}

    /// Topology identity only: no DDC requests and no brightness changes. EDR
    /// headroom notifications must not be mistaken for display replacement.
    public static func connectedSignatures() -> [UInt32: String] {
        let symbols = NativeSymbols()
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &count) == .success else { return [:] }
        var ids = [UInt32](repeating: 0, count: Int(count))
        guard CGGetOnlineDisplayList(count, &ids, &count) == .success else { return [:] }
        return Dictionary(uniqueKeysWithValues: ids.prefix(Int(count)).map {
            ($0, signature(for: $0, symbols: symbols))
        })
    }

    private static func signature(for id: UInt32, symbols: NativeSymbols) -> String {
        let path = symbols.info(for: id)["IODisplayLocation"] as? String ?? ""
        // A builtin activity change invalidates the automatic source (clamshell).
        // External HDR transitions can briefly change activity without changing
        // identity; those must not cancel their own mode-switch transaction.
        let nativeActivity = CGDisplayIsBuiltin(id) != 0 ? CGDisplayIsActive(id) : 1
        return "\(symbols.uuid(for: id) ?? "unknown")|\(CGDisplayVendorNumber(id))|\(CGDisplayModelNumber(id))|\(CGDisplaySerialNumber(id))|\(path)|\(nativeActivity)"
    }

    public func scan() async -> [HardwareDisplay] {
        (try? await queue.perform { self.scanSynchronously() }) ?? []
    }

    public func read(displayID: UInt32) async throws -> DDCBrightnessReading {
        try await queue.performCancellable { checkCancellation in
            let owner = self
            var connection = try owner.validConnection(for: displayID)
            connection.reading = try owner.read(
                displayID: displayID, connection: connection, checkCancellation: checkCancellation
            )
            owner.connections[displayID] = connection
            return connection.reading
        }
    }

    public func write(displayID: UInt32, level: Double) async throws -> DDCBrightnessReading {
        try await queue.performCancellable { checkCancellation in
            let owner = self
            var connection = try owner.validConnection(for: displayID)
            if let transport = connection.transport {
                connection.reading = try DDCChannel(transport: transport, checkCancellation: checkCancellation)
                    .writeBrightness(level, maximum: connection.reading.maximum)
            } else {
                guard let value = BrightnessLevel(level), let set = owner.symbols.setBrightness else { throw DDCError.invalidLevel }
                try checkCancellation()
                let status = set(displayID, Float(value.value))
                guard status == 0 else { throw DDCError.transportFailure(status) }
                try checkCancellation()
                connection.reading = try owner.readApple(displayID)
                guard abs(connection.reading.normalized - value.value) < 0.02 else {
                    throw DDCError.verificationFailed(
                        expected: UInt16((value.value * 10_000).rounded()), actual: connection.reading.current
                    )
                }
            }
            owner.connections[displayID] = connection
            return connection.reading
        }
    }

    private func scanSynchronously() -> [HardwareDisplay] {
        connections.removeAll()
        #if arch(arm64)
        let services = IOAVTransport.discover(symbols: symbols)
        #else
        let services: [IOAVTransport] = []
        #endif
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &count) == .success else { return [] }
        var ids = [UInt32](repeating: 0, count: Int(count))
        guard CGGetOnlineDisplayList(count, &ids, &count) == .success else { return [] }
        return ids.prefix(Int(count)).map { id in
            let info = symbols.info(for: id)
            let names = info["DisplayProductName"] as? [String: String]
            let name = names?["en_US"] ?? names?.values.first ?? L10n.text("Display %u", id)
            let path = info["IODisplayLocation"] as? String ?? ""
            let vendor = CGDisplayVendorNumber(id)
            let product = CGDisplayModelNumber(id)
            let uuid = symbols.uuid(for: id)
            let isBuiltin = CGDisplayIsBuiltin(id) != 0
            var backend: HardwareBackend = .unavailable
            do {
                let transport: IOAVTransport?
                let reading: DDCBrightnessReading
                if CGDisplayIsBuiltin(id) != 0 || vendor == 1552 {
                    backend = .apple
                    transport = nil
                    reading = try readApple(id)
                } else {
                    guard let match = DDCServiceMatcher.match(
                        path: path, vendor: vendor, product: product,
                        services: services.map(\.identity)
                    ), let matched = services.first(where: { $0.identity.registryID == match.registryID })
                    else { throw HardwareError.unavailable }
                    backend = .ddc
                    transport = matched
                    reading = try DDCChannel(transport: matched).readBrightness()
                }
                connections[id] = Connection(
                    path: path, vendor: vendor, product: product,
                    serial: CGDisplaySerialNumber(id), transport: transport, reading: reading
                )
                return HardwareDisplay(id: id, name: name, uuid: uuid, isBuiltin: isBuiltin, isActive: CGDisplayIsActive(id) != 0,
                                       signature: Self.signature(for: id, symbols: symbols),
                                       backend: backend, reading: reading, error: nil)
            } catch {
                return HardwareDisplay(id: id, name: name, uuid: uuid, isBuiltin: isBuiltin, isActive: CGDisplayIsActive(id) != 0,
                                       signature: Self.signature(for: id, symbols: symbols),
                                       backend: backend, reading: nil, error: error.localizedDescription)
            }
        }
    }

    private func validConnection(for displayID: UInt32) throws -> Connection {
        guard CGDisplayIsOnline(displayID) != 0 else { throw HardwareError.disconnected }
        guard let connection = connections[displayID] else { throw HardwareError.unavailable }
        guard CGDisplayVendorNumber(displayID) == connection.vendor,
              CGDisplayModelNumber(displayID) == connection.product,
              CGDisplaySerialNumber(displayID) == connection.serial,
              (symbols.info(for: displayID)["IODisplayLocation"] as? String ?? "") == connection.path
        else { throw HardwareError.displayChanged }
        return connection
    }

    private func read(
        displayID: UInt32, connection: Connection, checkCancellation: @escaping () throws -> Void = {}
    ) throws -> DDCBrightnessReading {
        try checkCancellation()
        if let transport = connection.transport {
            return try DDCChannel(transport: transport, checkCancellation: checkCancellation).readBrightness()
        }
        return try readApple(displayID)
    }

    private func readApple(_ id: UInt32) throws -> DDCBrightnessReading {
        guard let get = symbols.getBrightness, symbols.setBrightness != nil else { throw HardwareError.unavailable }
        var value: Float = 0
        let status = get(id, &value)
        guard status == 0 else { throw DDCError.transportFailure(status) }
        guard let level = BrightnessLevel(Double(value)) else { throw DDCError.invalidLevel }
        return try DDCBrightnessReading(current: UInt16((level.value * 10_000).rounded()), maximum: 10_000)
    }
}
