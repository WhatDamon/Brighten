// Registry pairing and IOAVService communication follow MonitorControl's
// Apple Silicon implementation. See LICENSE-THIRD-PARTY for its MIT notice.
import BrightenCore
import Darwin
import Foundation
import IOKit

final class IOAVTransport: DDCByteTransport {
    let identity: DDCServiceIdentity
    private let service: CFTypeRef
    private let symbols: NativeSymbols

    init(identity: DDCServiceIdentity, service: CFTypeRef, symbols: NativeSymbols) {
        self.identity = identity
        self.service = service
        self.symbols = symbols
    }

    func write(_ packet: [UInt8]) throws {
        try write(packet, checkCancellation: {})
    }

    func write(_ packet: [UInt8], checkCancellation: () throws -> Void) throws {
        guard let write = symbols.avWrite else { throw HardwareError.unavailable }
        var payload = packet
        var lastStatus: IOReturn = kIOReturnError
        var succeeded = false
        let start = ContinuousClock.now
        // Some monitor firmware requires the same command to be sent twice.
        for _ in 0..<2 {
            usleep(10_000)
            try checkCancellation()
            lastStatus = payload.withUnsafeMutableBytes {
                write(service, 0x37, 0x51, $0.baseAddress!, UInt32($0.count))
            }
            succeeded = succeeded || lastStatus == kIOReturnSuccess
            if lastStatus != kIOReturnSuccess, start.duration(to: .now) >= .seconds(3) { break }
        }
        guard succeeded else { throw DDCError.transportFailure(lastStatus) }
    }

    func read() throws -> [UInt8] {
        try read(checkCancellation: {})
    }

    func read(checkCancellation: () throws -> Void) throws -> [UInt8] {
        guard let read = symbols.avRead else { throw HardwareError.unavailable }
        usleep(50_000)
        try checkCancellation()
        var bytes = [UInt8](repeating: 0, count: 11)
        let status = bytes.withUnsafeMutableBytes {
            read(service, 0x37, 0, $0.baseAddress!, UInt32($0.count))
        }
        guard status == kIOReturnSuccess else { throw DDCError.transportFailure(status) }
        return bytes
    }

    func waitBeforeRetry() { usleep(20_000) }

    static func discover(symbols: NativeSymbols) -> [IOAVTransport] {
        guard let create = symbols.avCreate, symbols.avRead != nil, symbols.avWrite != nil else { return [] }
        let root = IORegistryGetRootEntry(kIOMainPortDefault)
        guard root != 0 else { return [] }
        defer { IOObjectRelease(root) }
        var iterator: io_iterator_t = 0
        guard IORegistryEntryCreateIterator(root, kIOServicePlane, IOOptionBits(kIORegistryIterateRecursively), &iterator) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(iterator) }

        var framebuffer: (path: String, vendor: UInt32?, product: UInt32?)?
        var results: [IOAVTransport] = []
        while true {
            let entry = IOIteratorNext(iterator)
            guard entry != 0 else { break }
            defer { IOObjectRelease(entry) }
            var name = [CChar](repeating: 0, count: 128)
            guard IORegistryEntryGetName(entry, &name) == KERN_SUCCESS else { continue }
            let nodeName = string(name)
            if nodeName == "AppleCLCD2" || nodeName == "IOMobileFramebufferShim" {
                var path = [CChar](repeating: 0, count: 4096)
                guard IORegistryEntryGetPath(entry, kIOServicePlane, &path) == KERN_SUCCESS else {
                    framebuffer = nil
                    continue
                }
                let attrs = properties(entry)["DisplayAttributes"] as? [String: Any]
                let product = attrs?["ProductAttributes"] as? [String: Any]
                framebuffer = (
                    string(path),
                    (product?["LegacyManufacturerID"] as? NSNumber)?.uint32Value,
                    (product?["ProductID"] as? NSNumber)?.uint32Value
                )
            } else if nodeName == "DCPAVServiceProxy", let framebuffer {
                guard properties(entry)["Location"] as? String == "External" else { continue }
                var registryID: UInt64 = 0
                guard IORegistryEntryGetRegistryEntryID(entry, &registryID) == KERN_SUCCESS,
                      let service = create(kCFAllocatorDefault, entry)?.takeRetainedValue() else { continue }
                let identity = DDCServiceIdentity(
                    registryID: registryID, framebufferPath: framebuffer.path,
                    vendor: framebuffer.vendor, product: framebuffer.product
                )
                results.append(IOAVTransport(identity: identity, service: service, symbols: symbols))
            }
        }
        return results
    }

    private static func properties(_ entry: io_registry_entry_t) -> [String: Any] {
        var raw: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(entry, &raw, kCFAllocatorDefault, 0) == KERN_SUCCESS else { return [:] }
        return raw?.takeRetainedValue() as? [String: Any] ?? [:]
    }

    private static func string(_ bytes: [CChar]) -> String {
        String(decoding: bytes.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }
}
