import AppKit
import BrightenCore
import CoreGraphics
import Darwin
import ApplicationServices

enum DisplayEffectsError: LocalizedError {
    case invalidInput
    case displayChanged
    case unavailable(String)
    case ownershipConflict(String)
    case coreGraphics(String, Int32)

    var errorDescription: String? {
        switch self {
        case .invalidInput: L10n.text("The display effect contains an invalid value or overlapping layers.")
        case .displayChanged: L10n.text("The display disconnected or its identity changed; stale effects were discarded.")
        case .unavailable(let reason), .ownershipConflict(let reason): reason
        case .coreGraphics(let operation, let code): L10n.text("%@ failed (CoreGraphics %d).", operation, code)
        }
    }
}

@MainActor
enum DisplayEffectsIdentity {
    static func uuid(for id: UInt32) -> String? {
        guard CGDisplayIsOnline(id) != 0, let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue(),
              let string = CFUUIDCreateString(nil, uuid) else { return nil }
        return string as String
    }

    static func screen(for id: UInt32) -> NSScreen? {
        NSScreen.screens.first { $0.displayID == id }
    }

    static func makePanel(screen: NSScreen) -> DisplayEffectsPanel {
        let window = DisplayEffectsPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
                                         backing: .buffered, defer: false, screen: screen)
        window.isReleasedWhenClosed = false
        window.backgroundColor = .clear
        window.isOpaque = false
        window.level = NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()))
        window.ignoresMouseEvents = true
        window.collectionBehavior = [.stationary, .canJoinAllSpaces, .ignoresCycle, .canJoinAllApplications, .fullScreenAuxiliary]
        window.hasShadow = false
        window.hidesOnDeactivate = false
        window.isFloatingPanel = false
        window.animationBehavior = .none
        return window
    }
}
