import BrightenCore
import SwiftUI
import Darwin
import OSLog

@MainActor
public enum BrightenApplication {
    public static func run() {
        let application = NSApplication.shared
        let delegate = AppDelegate()
        application.delegate = delegate
        withExtendedLifetime(delegate) { application.run() }
    }
}

/// The same settings content is shared by the scene and older AppKit windows.
@MainActor
struct BrightenScenes: Scene {
    let brightness: BrightnessController
    let displays: DisplayCatalog
    let input: BrightnessInputController
    let loginItem: LoginItemService
    let osdPreferences: OSDAppearancePreferences

    var body: some Scene {
        Settings {
            settingsView
        }
        .windowResizability(.contentSize)
    }

    var settingsView: some View {
        BrightnessSettingsView()
            .environment(displays)
            .environment(brightness)
            .environment(input)
            .environment(loginItem)
            .environment(osdPreferences)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let logger = Logger(subsystem: "org.damon233.brighten", category: "Application")
    private let brightness: BrightnessController
    private let displays: DisplayCatalog
    private let input: BrightnessInputController
    private let loginItem: LoginItemService
    private let osdPreferences: OSDAppearancePreferences
    private let settings: any SettingsPresenting
    private var menuBar: MenuBarController?
    private var terminationSignal: DispatchSourceSignal?
    private var isTerminating = false
    private var didLaunch = false
    private var reopenRequested = false

    override init() {
        let osdPreferences = OSDAppearancePreferences()
        let osd = OSDStyleController(preferences: osdPreferences)
        let displays = DisplayCatalog()
        let brightness = BrightnessController(osd: osd)
        let input = BrightnessInputController(brightness: brightness, displays: displays)
        let loginItem = LoginItemService()
        self.brightness = brightness
        self.displays = displays
        self.input = input
        self.loginItem = loginItem
        self.osdPreferences = osdPreferences
        let scene = BrightenScenes(brightness: brightness, displays: displays, input: input,
                                   loginItem: loginItem, osdPreferences: osdPreferences)
        if #available(macOS 26.0, *) {
            settings = SceneSettingsPresenter(scene: scene)
        } else {
            settings = SettingsWindowController { scene.settingsView }
        }
        super.init()
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        installMainMenu()
        settings.install()
        let presentation = MenuBarPopoverState()
        menuBar = MenuBarController(presentation: presentation, synchronize: { [weak brightness] in
            await brightness?.synchronizeReadings()
        }) { [weak self, displays, brightness, input] in
            BrightnessMenu(onOpenSettings: { [weak self] in self?.presentSettings() })
                .environment(displays)
                .environment(brightness)
                .environment(input)
                .environment(presentation)
        }
        input.start()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        didLaunch = true
        if AppLaunchBehavior.shouldOpenSettings(
            isLoginLaunch: AppLaunchBehavior.isLoginLaunch(NSAppleEventManager.shared().currentAppleEvent),
            menuIconVisible: UserDefaults.standard.object(forKey: "showMenuBarIcon") as? Bool ?? true,
            reopenRequested: reopenRequested
        ) {
            presentSettings()
        }
        // The development runner sends SIGTERM before replacing the bundle.
        // Restoration needs the main queue and the regular termination path.
        signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        source.setEventHandler {
            RunLoop.main.perform(inModes: [.common]) {
                MainActor.assumeIsolated { NSApp.terminate(nil) }
            }
        }
        source.resume()
        terminationSignal = source
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        logger.info("Reopening settings")
        if didLaunch { presentSettings() }
        else { reopenRequested = true }
        return false
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        logger.info("Last window closed; continuing in background")
        return false
    }

    private func presentSettings() {
        menuBar?.close()
        settings.show()
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func showSettings(_ sender: Any?) { presentSettings() }

    private func installMainMenu() {
        let menu = NSMenu()
        let applicationItem = NSMenuItem()
        let applicationMenu = NSMenu(title: "Brighten")
        let settingsItem = NSMenuItem(title: L10n.text("Settings…"), action: #selector(showSettings(_:)), keyEquivalent: ",")
        settingsItem.target = self
        applicationMenu.addItem(settingsItem)
        applicationMenu.addItem(.separator())
        applicationMenu.addItem(withTitle: L10n.text("Quit Brighten"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        applicationItem.submenu = applicationMenu
        menu.addItem(applicationItem)

        let windowItem = NSMenuItem()
        let windowMenu = NSMenu(title: L10n.text("Window"))
        windowMenu.addItem(withTitle: L10n.text("Close Window"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowItem.submenu = windowMenu
        menu.addItem(windowItem)
        NSApp.mainMenu = menu
        NSApp.windowsMenu = windowMenu
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard !isTerminating else { return .terminateLater }
        isTerminating = true
        menuBar?.stop()
        input.stop()
        Task {
            await brightness.terminateRestoringEffects()
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    func applicationWillTerminate(_ notification: Notification) {
        menuBar?.stop()
        input.stop()
        brightness.prepareForTermination()
    }
}
