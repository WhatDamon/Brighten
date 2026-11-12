import BrightenHardware
import Foundation

@MainActor
final class NativeBrightnessSource: AutoBrightnessMonitoring {
    private var token = UUID()
    private var change: (@MainActor @Sendable (Double?) -> Void)?
    private var monitor: NativeBrightnessMonitor?

    private func makeMonitor() -> NativeBrightnessMonitor {
        NativeBrightnessMonitor { [weak self] sample in
            Task { @MainActor in
                guard let self, self.token == sample.token else { return }
                self.change?(sample.value)
            }
        }
    }

    func observe(displayID: UInt32, identity: String, change: @escaping @MainActor @Sendable (Double?) -> Void) {
        token = UUID()
        self.change = change
        if monitor == nil { monitor = makeMonitor() }
        monitor?.observe(displayID: displayID, identity: identity, token: token)
    }

    func poll() async { _ = await monitor?.poll() }

    func stop() {
        token = UUID()
        change = nil
        monitor?.stop()
    }
}
