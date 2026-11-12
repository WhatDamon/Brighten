import Foundation

/// A background read belongs to both a topology and a particular desired value.
public struct BrightnessReadToken: Equatable, Sendable {
    public let topology: UUID
    public let request: UInt64

    public init(topology: UUID, request: UInt64) {
        self.topology = topology
        self.request = request
    }

    public func canAdopt(current: BrightnessReadToken, hasOutstandingWrite: Bool) -> Bool {
        self == current && !hasOutstandingWrite
    }
}
