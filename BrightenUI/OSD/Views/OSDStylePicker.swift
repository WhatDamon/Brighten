import BrightenCore
import SwiftUI

/// Keeps availability and selection in one control for every settings host.
struct OSDStylePicker: View {
    let preferences: OSDAppearancePreferences

    var body: some View {
        Picker(L10n.text("OSD style"), selection: Binding(
            get: { preferences.appearance }, set: { preferences.appearance = $0 }
        )) {
            Text(L10n.text("macOS 27 Style")).tag(OSDAppearance.system)
                .disabled(!preferences.isAvailable(.system))
            Text(L10n.text("macOS 26 Style")).tag(OSDAppearance.tahoe)
                .disabled(!preferences.isAvailable(.tahoe))
            Text(L10n.text("Classic")).tag(OSDAppearance.traditional)
            Text(L10n.text("Classic · Liquid Glass")).tag(OSDAppearance.traditionalGlass)
                .disabled(!preferences.isAvailable(.traditionalGlass))
            Text(L10n.text("OS X 10.9 Style")).tag(OSDAppearance.legacy)
        }
    }
}
