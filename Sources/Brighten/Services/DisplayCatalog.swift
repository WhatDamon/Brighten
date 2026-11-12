import AppKit
import Observation

struct DisplayOption: Identifiable {
    let id: CGDirectDisplayID
    let name: String
}

@MainActor
@Observable
final class DisplayCatalog {
    private(set) var options: [DisplayOption] = []
    @ObservationIgnored private var screenObserver: NSObjectProtocol?

    init() {
        refresh()
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    func screen(for id: CGDirectDisplayID) -> NSScreen? {
        if id != 0 {
            return NSScreen.screens.first(where: { $0.displayID == id })
        }
        let pointer = NSEvent.mouseLocation
        return NSScreen.screens.first(where: { NSMouseInRect(pointer, $0.frame, false) })
            ?? NSScreen.main
    }

    var displayUnderPointer: CGDirectDisplayID? {
        let pointer = NSEvent.mouseLocation
        return NSScreen.screens.first(where: { NSMouseInRect(pointer, $0.frame, false) })?.displayID
    }

    private func refresh() {
        options = NSScreen.screens.compactMap { screen in
            guard let id = screen.displayID else { return nil }
            return DisplayOption(id: id, name: screen.localizedName)
        }
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}
