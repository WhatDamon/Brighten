import SwiftUI
import Darwin

@MainActor
@main
struct BrightenApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var osd: OSDController
    @State private var displays: DisplayCatalog
    @State private var brightness: BrightnessController
    @State private var input: BrightnessInputController

    init() {
        let osd = OSDController()
        let displays = DisplayCatalog()
        _osd = State(initialValue: osd)
        _displays = State(initialValue: displays)
        let brightness = BrightnessController(osd: osd, displays: displays)
        _brightness = State(initialValue: brightness)
        let input = BrightnessInputController(brightness: brightness, displays: displays)
        _input = State(initialValue: input)
        input.start()
        AppDelegate.onTermination = { [weak input, weak brightness] in
            input?.stop()
            await brightness?.terminateRestoringEffects()
        }
        AppDelegate.onEmergencyTermination = { [weak input, weak brightness] in
            input?.stop()
            brightness?.prepareForTermination()
        }
    }

    var body: some Scene {
        WindowGroup("Brighten", id: "preview") {
            BrightnessView()
                .environment(osd)
                .environment(displays)
                .environment(brightness)
                .environment(input)
        }
        .defaultSize(width: 440, height: 300)
        .windowResizability(.contentSize)

        MenuBarExtra("Brighten", systemImage: "sun.max") {
            BrightnessMenu()
                .environment(osd)
                .environment(displays)
                .environment(brightness)
                .environment(input)
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    static var onTermination: (() async -> Void)?
    static var onEmergencyTermination: (() -> Void)?
    private var terminationSignal: DispatchSourceSignal?
    private var isTerminating = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        // The development runner sends SIGTERM before replacing the bundle.
        // Route it through normal termination so owned Gamma/HDR can be restored.
        signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        source.setEventHandler {
            // AppKit's deferred-termination loop must not be entered while GCD
            // is draining the main queue: restoration needs that queue as well.
            RunLoop.main.perform(inModes: [.common]) {
                MainActor.assumeIsolated { NSApp.terminate(nil) }
            }
        }
        source.resume()
        terminationSignal = source
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard !isTerminating else { return .terminateLater }
        isTerminating = true
        Task {
            await Self.onTermination?()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    func applicationWillTerminate(_ notification: Notification) { Self.onEmergencyTermination?() }
}
