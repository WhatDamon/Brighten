import Foundation
import Testing
@testable import BrightenHardware

struct NativeBrightnessMonitorTests {
    @Test func observesOnlyTheSelectedNativeSourceAndAcceptsZero() async throws {
        let driver = NativeFixture()
        let values = NativeSamples()
        let monitor = NativeBrightnessMonitor(driver: driver) { values.append($0) }
        let token = UUID()
        monitor.observe(displayID: 1, identity: "builtin", token: token)
        let sample = await monitor.poll()
        #expect(sample?.value == 0)
        #expect(sample?.identity == "builtin")
        #expect(sample?.token == token)
        #expect(driver.readIDs.allSatisfy { $0 == 1 })
        monitor.stop()
        #expect(await monitor.poll() == nil)
        #expect(driver.unsubscribed == [1])
    }

    @Test func callbacksFromAnOldSourceDoNotReadOrPublishAfterReplacement() async throws {
        let driver = NativeFixture()
        let values = NativeSamples()
        let monitor = NativeBrightnessMonitor(driver: driver) { values.append($0) }
        monitor.observe(displayID: 1, identity: "old", token: UUID())
        _ = await monitor.poll()
        let oldCallback = driver.callback
        let token = UUID()
        monitor.observe(displayID: 2, identity: "new", token: token)
        _ = await monitor.poll()
        let before = driver.readIDs.count
        oldCallback?()
        _ = await monitor.poll()
        #expect(driver.readIDs.dropFirst(before).allSatisfy { $0 == 2 })
        #expect(values.last?.token == token)
        monitor.stop()
        _ = await monitor.poll()
    }

    @Test func unavailableAndNonfiniteReadingsAreNotReportedAsMaximumBrightness() async {
        let driver = NativeFixture()
        let monitor = NativeBrightnessMonitor(driver: driver) { _ in }
        driver.value = .nan
        monitor.observe(displayID: 1, identity: "builtin", token: UUID())
        #expect(await monitor.poll()?.value == nil)
        driver.value = nil
        #expect(await monitor.poll()?.value == nil)
        monitor.stop()
        _ = await monitor.poll()
    }
}

private final class NativeFixture: NativeBrightnessDriving, @unchecked Sendable {
    private let lock = NSLock()
    private var sample: Double? = 0
    private var reads: [UInt32] = []
    private var stopped: [UInt32] = []
    private var handler: (@Sendable () -> Void)?
    var value: Double? {
        get { lock.lock(); defer { lock.unlock() }; return sample }
        set { lock.lock(); defer { lock.unlock() }; sample = newValue }
    }
    var readIDs: [UInt32] { lock.lock(); defer { lock.unlock() }; return reads }
    var unsubscribed: [UInt32] { lock.lock(); defer { lock.unlock() }; return stopped }
    var callback: (@Sendable () -> Void)? { lock.lock(); defer { lock.unlock() }; return handler }
    func read(displayID: UInt32, identity: String) -> Double? {
        lock.lock(); defer { lock.unlock() }
        reads.append(displayID)
        return sample
    }
    func subscribe(displayID: UInt32, callback: @escaping @Sendable () -> Void) {
        lock.lock(); defer { lock.unlock() }; handler = callback
    }
    func unsubscribe(displayID: UInt32) {
        lock.lock(); defer { lock.unlock() }; stopped.append(displayID); handler = nil
    }
}

private final class NativeSamples: @unchecked Sendable {
    private let lock = NSLock()
    private var samples: [NativeBrightnessSample] = []
    func append(_ value: NativeBrightnessSample) { lock.lock(); defer { lock.unlock() }; samples.append(value) }
    var last: NativeBrightnessSample? { lock.lock(); defer { lock.unlock() }; return samples.last }
}
