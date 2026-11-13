import BrightenCore
import SwiftUI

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
