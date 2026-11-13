import BrightenCore
import BrightenHardware
import Foundation

@main
struct BrightenDDCProbe {
    static func main() async throws {
        let hardware = DisplayHardware()
        let displays = await hardware.scan()
        for display in displays {
            let value = display.reading.map { "\($0.current)/\($0.maximum)" } ?? "—"
            print("\(display.id) \(display.name) [\(display.backend.localizedName)] \(value) \(display.error ?? "")")
        }
        let arguments = CommandLine.arguments
        guard arguments.count > 1 else { return }
        guard arguments.count == 3, arguments[1] == "--verify-write", let id = UInt32(arguments[2]),
              displays.contains(where: { $0.id == id && $0.backend == .ddc && $0.canControl })
        else { throw ProbeError.invalidArguments }

        let original = try await hardware.read(displayID: id)
        let target = original.current > 0 ? original.current - 1 : 1
        print("VERIFY display=\(id) original=\(original.current) target=\(target) maximum=\(original.maximum)")
        do {
            let changed = try await hardware.write(displayID: id, level: Double(target) / Double(original.maximum))
            let checked = try await hardware.read(displayID: id)
            print("WRITTEN \(changed.current); INDEPENDENT READBACK \(checked.current)")
            guard checked.current == target else { throw ProbeError.readbackMismatch }
        } catch {
            _ = try await hardware.write(displayID: id, level: original.normalized)
            print("RESTORED after failed verification")
            throw error
        }
        let restored = try await hardware.write(displayID: id, level: original.normalized)
        let final = try await hardware.read(displayID: id)
        print("RESTORED \(restored.current); FINAL READBACK \(final.current)")
        guard final.current == original.current else { throw ProbeError.readbackMismatch }
    }
}

private enum ProbeError: Error, LocalizedError {
    case invalidArguments
    case readbackMismatch

    var errorDescription: String? {
        switch self {
        case .invalidArguments: L10n.text("Usage: BrightenDDCProbe [--verify-write <DDC display ID>]")
        case .readbackMismatch: L10n.text("Hardware readback did not match the requested brightness.")
        }
    }
}
