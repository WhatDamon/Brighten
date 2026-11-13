import BrightenCore
import SwiftUI

struct BrightnessKeyboardPermission: View {
    @Environment(BrightnessInputController.self) private var input

    var body: some View {
        if input.keys.isEnabled && !input.keys.isActive {
            Button(input.keys.needsPermission ? L10n.text("Allow brightness key control…") : L10n.text("Retry brightness key control")) {
                input.keys.requestPermission()
            }
            .help(L10n.text("Allow Brighten in System Settings > Privacy & Security > Accessibility to control the display under the pointer with F1/F2."))
        }
    }
}

struct AutomaticBrightnessToggle: View {
    @Environment(BrightnessInputController.self) private var input

    var body: some View {
        if input.automatic.hasBuiltin {
            VStack(alignment: .leading, spacing: 4) {
                Toggle(L10n.text("Automatic brightness"), isOn: Binding(
                    get: { input.automatic.isEnabled }, set: { input.automatic.isEnabled = $0 }
                ))
                .help(L10n.text("Adjust external displays with the built-in display while preserving their brightness offsets."))
                // One persistent caption keeps the Form row and menu height
                // stable as the native source starts, fails, or recovers.
                ZStack(alignment: .topLeading) {
                    Text(L10n.text("Automatic brightness is paused. External displays keep their current brightness."))
                        .hidden().accessibilityHidden(true)
                    Text(L10n.text("Adjust external displays with the built-in display while preserving their brightness offsets."))
                        .hidden().accessibilityHidden(true)
                    Text(input.automatic.isSourceUnavailable
                         ? L10n.text("Automatic brightness is paused. External displays keep their current brightness.")
                         : L10n.text("Adjust external displays with the built-in display while preserving their brightness offsets."))
                }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.identity)
                    .animation(nil, value: input.automatic.isSourceUnavailable)
            }
        }
    }
}
