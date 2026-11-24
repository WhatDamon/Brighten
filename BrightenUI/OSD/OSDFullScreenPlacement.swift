import AppKit
import Darwin

/// Supplies the menu bar's current height only for the target display's full-screen Space.
@MainActor
enum OSDFullScreenPlacement {
    private static let spaces = SpaceQueries()

    static func menuBarHeight(on displayID: CGDirectDisplayID) -> CGFloat? {
        guard #available(macOS 26.2, *),
              spaces?.isFullScreen(displayID) == true,
              let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]],
              !windows.isEmpty
        else { return nil }
        // CGWindow bounds and CGDisplayBounds share the same top-left origin.
        return menuBarHeight(in: CGDisplayBounds(displayID), windows: windows)
    }

    static func menuBarHeight(in display: CGRect, windows: [[String: Any]]) -> CGFloat? {
        guard !display.isEmpty, !display.isInfinite else { return nil }
        let menuLevel = Int(CGWindowLevelForKey(.mainMenuWindow))
        var height: CGFloat = 0
        for window in windows {
            guard window[kCGWindowLayer as String] as? Int == menuLevel,
                  let rawBounds = window[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: rawBounds),
                  abs(bounds.minX - display.minX) <= 1,
                  abs(bounds.maxX - display.maxX) <= 1,
                  bounds.minY <= display.minY + 1,
                  bounds.height <= 80,
                  (window[kCGWindowAlpha as String] as? Double ?? 1) > 0
            else { continue }
            let overlap = bounds.intersection(display)
            if !overlap.isEmpty { height = max(height, overlap.height) }
        }
        return height
    }
}

/// AppKit window notifications only cover windows owned by Brighten. Read the
/// current Space for the display through SkyLight and treat unknown types as desktop placement.
private final class SpaceQueries {
    private typealias MainConnection = @convention(c) () -> Int32
    private typealias CurrentSpace = @convention(c) (Int32, CFString) -> UInt64
    private typealias SpaceType = @convention(c) (Int32, UInt64) -> Int32

    private let image: UnsafeMutableRawPointer
    private let mainConnection: MainConnection
    private let currentSpace: CurrentSpace
    private let spaceType: SpaceType

    init?() {
        guard let image = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY | RTLD_LOCAL)
        else { return nil }
        guard let main = dlsym(image, "SLSMainConnectionID"),
              let current = dlsym(image, "SLSManagedDisplayGetCurrentSpace"),
              let type = dlsym(image, "SLSSpaceGetType") else {
            dlclose(image)
            return nil
        }
        self.image = image
        mainConnection = unsafeBitCast(main, to: MainConnection.self)
        currentSpace = unsafeBitCast(current, to: CurrentSpace.self)
        spaceType = unsafeBitCast(type, to: SpaceType.self)
    }

    deinit { dlclose(image) }

    func isFullScreen(_ displayID: CGDirectDisplayID) -> Bool {
        let connection = mainConnection()
        guard connection > 0,
              let uuid = CGDisplayCreateUUIDFromDisplayID(displayID)?.takeRetainedValue(),
              let identifier = CFUUIDCreateString(nil, uuid) else { return false }
        let space = currentSpace(connection, identifier)
        // SkyLight reports native full-screen Spaces (including Split View) as type 4.
        return space != 0 && spaceType(connection, space) == 4
    }
}
