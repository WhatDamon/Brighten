import SwiftUI

@MainActor
@main
struct BrightenApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var osd: OSDController
    @State private var displays: DisplayCatalog
    @State private var brightness: BrightnessController

    init() {
        let osd = OSDController()
        let displays = DisplayCatalog()
        _osd = State(initialValue: osd)
        _displays = State(initialValue: displays)
        _brightness = State(initialValue: BrightnessController(osd: osd, displays: displays))
    }

    var body: some Scene {
        WindowGroup("Brighten", id: "preview") {
            BrightnessView()
                .environment(osd)
                .environment(displays)
                .environment(brightness)
        }
        .defaultSize(width: 440, height: 300)
        .windowResizability(.contentSize)

        MenuBarExtra("Brighten", systemImage: "sun.max") {
            BrightnessMenu()
                .environment(osd)
                .environment(displays)
                .environment(brightness)
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }
}
