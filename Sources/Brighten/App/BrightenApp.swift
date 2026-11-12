import SwiftUI

@MainActor
@main
struct BrightenApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var osd = OSDController()
    @State private var displays = DisplayCatalog()

    var body: some Scene {
        WindowGroup("Brighten", id: "preview") {
            PreviewView()
                .environment(osd)
                .environment(displays)
        }
        .defaultSize(width: 440, height: 300)
        .windowResizability(.contentSize)

        MenuBarExtra("Brighten", systemImage: "sun.max") {
            PreviewMenu()
                .environment(osd)
                .environment(displays)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }
}
