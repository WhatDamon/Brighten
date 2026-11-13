import BrightenCore
import SwiftUI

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
