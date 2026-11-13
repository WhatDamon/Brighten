import Foundation

/// Serializes complete transactions and drops cancelled work before it can
/// issue hardware calls. A synchronous I/O call already in flight must finish.
final class HardwareQueue: @unchecked Sendable {
    private let queue = DispatchQueue(label: "org.damon233.brighten.hardware", qos: .userInitiated)

    func perform<T: Sendable>(_ operation: @escaping @Sendable () throws -> T) async throws -> T {
        try await performCancellable { _ in try operation() }
    }

    func performCancellable<T: Sendable>(
        _ operation: @escaping @Sendable (@escaping @Sendable () throws -> Void) throws -> T
    ) async throws -> T {
        let cancellation = CancellationFlag()
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await withCheckedThrowingContinuation { continuation in
                queue.async {
                    guard !cancellation.isCancelled else {
                        continuation.resume(throwing: CancellationError())
                        return
                    }
                    do {
                        let value = try operation {
                            if cancellation.isCancelled { throw CancellationError() }
                        }
                        if cancellation.isCancelled { continuation.resume(throwing: CancellationError()) }
                        else { continuation.resume(returning: value) }
                    } catch {
                        continuation.resume(throwing: cancellation.isCancelled ? CancellationError() : error)
                    }
                }
            }
        } onCancel: {
            cancellation.cancel()
        }
    }
}

private final class CancellationFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false

    func cancel() { lock.lock(); defer { lock.unlock() }; cancelled = true }
    var isCancelled: Bool { lock.lock(); defer { lock.unlock() }; return cancelled }
}
