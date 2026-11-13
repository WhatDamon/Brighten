import AppKit
import Carbon
import Testing
@testable import BrightenUI

struct AppLaunchBehaviorTests {
    @Test func loginLaunchDoesNotOpenSettingsEvenWithTheMenuIconHidden() {
        #expect(!AppLaunchBehavior.shouldOpenSettings(isLoginLaunch: true, menuIconVisible: false, reopenRequested: true))
        #expect(!AppLaunchBehavior.shouldOpenSettings(isLoginLaunch: true, menuIconVisible: true, reopenRequested: false))
        #expect(AppLaunchBehavior.shouldOpenSettings(isLoginLaunch: false, menuIconVisible: false, reopenRequested: false))
        #expect(AppLaunchBehavior.shouldOpenSettings(isLoginLaunch: false, menuIconVisible: true, reopenRequested: true))
        #expect(!AppLaunchBehavior.shouldOpenSettings(isLoginLaunch: false, menuIconVisible: true, reopenRequested: false))
    }

    @Test func onlyTheLoginOpenApplicationEventIsTreatedAsAnAutomaticLaunch() {
        let event = NSAppleEventDescriptor(eventClass: AEEventClass(kCoreEventClass),
            eventID: AEEventID(kAEOpenApplication), targetDescriptor: nil,
            returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
        #expect(!AppLaunchBehavior.isLoginLaunch(event))
        event.setParam(NSAppleEventDescriptor(enumCode: OSType(keyAELaunchedAsLogInItem)), forKeyword: AEKeyword(keyAEPropData))
        #expect(AppLaunchBehavior.isLoginLaunch(event))
        event.setParam(NSAppleEventDescriptor(enumCode: OSType(keyAELaunchedAsServiceItem)), forKeyword: AEKeyword(keyAEPropData))
        #expect(!AppLaunchBehavior.isLoginLaunch(event))
        let reopen = NSAppleEventDescriptor(eventClass: AEEventClass(kCoreEventClass),
            eventID: AEEventID(kAEReopenApplication), targetDescriptor: nil,
            returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID))
        reopen.setParam(NSAppleEventDescriptor(enumCode: OSType(keyAELaunchedAsLogInItem)), forKeyword: AEKeyword(keyAEPropData))
        #expect(!AppLaunchBehavior.isLoginLaunch(reopen))
        #expect(!AppLaunchBehavior.isLoginLaunch(nil))
    }
}
