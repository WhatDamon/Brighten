import AppKit
import BrightenCore
import SwiftUI

struct BrightnessMenu: View {
    @Environment(DisplayCatalog.self) private var displays
    @Environment(BrightnessController.self) private var brightness
    @Environment(MenuBarPopoverState.self) private var presentation
    let onOpenSettings: @MainActor () -> Void
    @State private var contentHeight: CGFloat = 240

    var body: some View {
        ScrollView {
            controls
                .frame(width: presentation.width)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(width: presentation.width, height: min(max(1, contentHeight), presentation.maximumHeight))
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 14) {
            if brightness.isLoading {
                ProgressView(L10n.text("Reading brightness…")).controlSize(.small)
            } else if displays.options.isEmpty {
                Text(L10n.text("No displays found."))
                    .foregroundStyle(.secondary)
                Button(L10n.text("Retry")) { Task { await brightness.refresh() } }
            }
            ForEach(displays.options) { display in
                if let state = brightness.devices[display.id] {
                    VStack(alignment: .leading, spacing: 6) {
                        if displays.options.count > 1 {
                            Text(display.name)
                                .font(.headline)
                                .lineLimit(1)
                                .help(display.name)
                        }
                        if state.canControl {
                            BrightnessSliderRow(displayID: display.id, state: state)
                        }
                        if state.isChangingMode {
                            ProgressView(L10n.text("Updating display settings…")).controlSize(.small)
                        } else if state.needsHDRRecovery {
                            Text(L10n.text("Brightness control is paused."))
                                .font(.caption).foregroundStyle(.secondary)
                            Button(L10n.text("Restore display settings")) { brightness.setHDRBoost(false, for: display.id) }
                                .disabled(brightness.isLoading)
                        } else if state.error != nil {
                            HStack {
                                Text(L10n.text("Brightness cannot be adjusted right now."))
                                    .font(.caption).foregroundStyle(.secondary)
                                Spacer()
                                Button(L10n.text("Retry")) { Task { await brightness.refresh() } }
                                    .disabled(brightness.isLoading)
                            }
                        } else if !state.canControl {
                            Text(L10n.text("Brightness control is not available for this screen."))
                                .font(.caption).foregroundStyle(.secondary)
                            if state.hardware.uuid != nil {
                                Button(L10n.text("Enable software brightness…"), action: onOpenSettings)
                            }
                        } else if !state.hardware.canControl || state.externalHDRActive {
                            Text(L10n.text("Software brightness"))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
            }

            Divider()
            BrightnessKeyboardPermission()
            AutomaticBrightnessToggle()
            HStack {
                Button(L10n.text("Settings…"), action: onOpenSettings)
                    .keyboardShortcut(",")
                Spacer()
                Button(L10n.text("Quit")) { NSApp.terminate(nil) }
                    .keyboardShortcut("q")
            }
        }
        .buttonStyle(.borderless)
        .padding(16)
    }
}
