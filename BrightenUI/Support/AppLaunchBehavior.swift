import AppKit
import Carbon

enum AppLaunchBehavior {
    static func isLoginLaunch(_ event: NSAppleEventDescriptor?) -> Bool {
        guard let event, event.eventClass == AEEventClass(kCoreEventClass),
              event.eventID == AEEventID(kAEOpenApplication) else { return false }
        return event.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue
            == OSType(keyAELaunchedAsLogInItem)
    }

    static func shouldOpenSettings(isLoginLaunch: Bool, menuIconVisible: Bool, reopenRequested: Bool) -> Bool {
        !isLoginLaunch && (reopenRequested || !menuIconVisible)
    }
}
