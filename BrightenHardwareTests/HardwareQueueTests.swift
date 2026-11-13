import Foundation
import Testing
@testable import BrightenHardware

struct HardwareQueueTests {
    @Test(arguments: [false, true])
    func cancellationOfAnActiveTransactionIsVisibleBeforeItsNextHardwareCall(nativeFails: Bool) async throws {
        let queue = HardwareQueue()
        let entered = DispatchSemaphore(value: 0)
        let release = DispatchSemaphore(value: 0)
        defer { release.signal() }
        let nextCall = ExecutionFlag()
        let operation = Task {
            try await queue.performCancellable { checkCancellation in
                entered.signal()
                _ = release.wait(timeout: .now() + 5)
                if nativeFails { throw SimulatedDriverFailure.failed }
                try checkCancellation()
                nextCall.mark()
                return 1
            }
        }
        let started = await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                continuation.resume(returning: entered.wait(timeout: .now() + 3))
            }
        }
        #expect(started == .success)
        operation.cancel()
        release.signal()
        switch await operation.result {
        case .success: Issue.record("Cancelled active transaction continued issuing calls")
        case .failure(let error): #expect(error is CancellationError)
        }
        #expect(!nextCall.wasExecuted)
    }

    @Test func cancelledQueuedWorkNeverTouchesHardware() async throws {
        let queue = HardwareQueue()
        let entered = DispatchSemaphore(value: 0)
        let release = DispatchSemaphore(value: 0)
        defer { release.signal() }
        let first = Task {
            try await queue.perform {
                entered.signal()
                _ = release.wait(timeout: .now() + 5)
                return 1
            }
        }
        let started = await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                continuation.resume(returning: entered.wait(timeout: .now() + 3))
            }
        }
        #expect(started == .success)
        let executed = ExecutionFlag()
        let second = Task {
            try await queue.perform {
                executed.mark()
                return 2
            }
        }
        await Task.yield()
        second.cancel()
        release.signal()
        _ = try await first.value
        switch await second.result {
        case .success: Issue.record("Cancelled queued work was executed")
        case .failure(let error): #expect(error is CancellationError)
        }
        #expect(!executed.wasExecuted)
    }
}

private enum SimulatedDriverFailure: Error { case failed }

private final class ExecutionFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var executed = false

    func mark() { lock.lock(); defer { lock.unlock() }; executed = true }
    var wasExecuted: Bool { lock.lock(); defer { lock.unlock() }; return executed }
}
