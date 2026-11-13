import SwiftUI

struct BrightnessSettingsView: View {
    var body: some View {
        TabView {
            GeneralSettingsView()
                .tabItem { Label("通用", systemImage: "gearshape") }
            DisplaySettingsView()
                .tabItem { Label("显示器", systemImage: "display") }
            AboutSettingsView()
                .tabItem { Label("关于", systemImage: "info.circle") }
        }
        .frame(width: 600, height: 480)
    }
}
