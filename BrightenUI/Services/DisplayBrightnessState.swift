import BrightenCore
import BrightenHardware

struct DisplayBrightnessState {
    let hardware: HardwareDisplay
    var confirmed: DDCBrightnessReading?
    var level: Double
    var confirmedLevel: Double
    var preferences: BrightnessPreferences
    var hdrCapability: DisplayHDRCapability
    var hdrBoostEnabled = false
    var externalHDRActive = false
    var hasSoftwareOutput = false
    var isChangingMode = false
    var needsHDRRecovery = false
    var hdrFailureReason: String?
    var isWriting = false
    var error: String?

    var maximumLevel: Double { hdrBoostEnabled ? 2 : 1 }
    /// Each DDC target is a slow, verified hardware transaction. Software-only
    /// HDR output on the same monitor can still use smooth transitions.
    var usesDDCBrightness: Bool {
        hardware.backend == .ddc && hardware.canControl && !hdrBoostEnabled && !externalHDRActive
    }
    var canControl: Bool {
        !needsHDRRecovery && (hardware.canControl || (hardware.uuid != nil && (hdrBoostEnabled || externalHDRActive || preferences.softwareDimming != .disabled)))
    }
    var backendDescription: String {
        if hdrBoostEnabled { return hardware.isBuiltin ? L10n.text("macOS + EDR boost") : L10n.text("HDR · software dimming") }
        if externalHDRActive { return L10n.text("HDR · software dimming") }
        if !hardware.canControl { return preferences.softwareDimming == .shade ? L10n.text("Software shade dimming") : L10n.text("Software gamma dimming") }
        return hasSoftwareOutput ? L10n.text("%@ + software dimming", hardware.backend.localizedName) : hardware.backend.localizedName
    }
}
