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
