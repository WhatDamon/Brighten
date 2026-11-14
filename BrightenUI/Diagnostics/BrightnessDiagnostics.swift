import Foundation

enum BrightnessDiagnostics {
    @MainActor
    static func text(brightness: BrightnessController, displays: DisplayCatalog,
                     input: BrightnessInputController, information: AppInformation = .init()) -> String {
        var lines = ["\(information.name) \(information.version) (\(information.build))",
                     information.bundleIdentifier, ProcessInfo.processInfo.operatingSystemVersionString]
        if #available(macOS 26.0, *) {
            lines.append("OSD glass: \(SystemOSDGlass.diagnosticDescription)")
        }
        lines.append("Keyboard: enabled=\(input.keys.isEnabled), active=\(input.keys.isActive), needsPermission=\(input.keys.needsPermission)")
        lines.append("Automatic: enabled=\(input.automatic.isEnabled), hasBuiltin=\(input.automatic.hasBuiltin), paused=\(input.automatic.isPaused)")
        for display in displays.options {
            guard let state = brightness.devices[display.id] else { continue }
            lines.append("\(display.name): \(state.backendDescription), \(state.level), curve=\(state.preferences.curveExponent), dimming=\(state.preferences.softwareDimming.rawValue)")
            if let error = state.error { lines.append(error) }
            if let reason = state.hdrFailureReason { lines.append(reason) }
        }
        return lines.joined(separator: "\n")
    }
}
