import BrightenCore
import SwiftUI

struct BrightnessSettingsView: View {
    @State private var selectedDisplayID: UInt32?
    // The AppKit host supplies toolbar navigation on macOS 14–15. The Settings
    // scene owns native tab navigation on newer systems, with identical pages.
    var navigation: SettingsNavigation?

    var body: some View {
        Group {
            if let navigation {
                page(navigation.selection)
            } else {
                TabView {
                    ForEach(SettingsPage.allCases, id: \.self) { selection in
                        page(selection)
                            .tabItem { Label(selection.title, systemImage: selection.symbol) }
                    }
                }
            }
        }
        .frame(width: 600, height: 480)
    }

    @ViewBuilder
    private func page(_ selection: SettingsPage) -> some View {
        switch selection {
        case .general: GeneralSettingsView()
        case .displays: DisplaySettingsView(selectedID: $selectedDisplayID)
        case .about: AboutSettingsView()
        }
    }
}
