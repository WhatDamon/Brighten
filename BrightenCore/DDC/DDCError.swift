import Foundation

public enum DDCError: Error, Equatable, Sendable, LocalizedError {
    case invalidReply
    case checksumMismatch
    case unexpectedVCP(UInt8)
    case unsupportedVCP
    case invalidRange
    case invalidLevel
    case transportFailure(Int32)
    case verificationFailed(expected: UInt16, actual: UInt16)

    public var errorDescription: String? {
        switch self {
        case .invalidReply, .checksumMismatch, .unexpectedVCP:
            L10n.text("The display returned invalid brightness data. Check its DDC/CI settings and connection.")
        case .unsupportedVCP:
            L10n.text("The display does not support brightness control over DDC/CI.")
        case .invalidRange:
            L10n.text("The display returned an invalid brightness range.")
        case .invalidLevel:
            L10n.text("The brightness value is invalid.")
        case .transportFailure(let status):
            L10n.text("DDC/CI communication failed (%@).", String(UInt32(bitPattern: status), radix: 16))
        case .verificationFailed(let expected, let actual):
            L10n.text("Brightness verification failed: requested %u, actual %u.", UInt32(expected), UInt32(actual))
        }
    }
}
