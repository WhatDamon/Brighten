import BrightenCore
import SwiftUI

struct BrightnessSettingsView: View {
    var body: some View {
        TabView {
            GeneralSettingsView()
                .tabItem { Label(L10n.text("General"), systemImage: "gearshape") }
            DisplaySettingsView()
                .tabItem { Label(L10n.text("Displays"), systemImage: "display") }
            AboutSettingsView()
                .tabItem { Label(L10n.text("About"), systemImage: "info.circle") }
        }
        .frame(width: 600, height: 480)
    }
}
