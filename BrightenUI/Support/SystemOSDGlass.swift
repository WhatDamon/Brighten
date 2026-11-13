import Darwin
import Foundation
import OSLog
import SwiftUI

@available(macOS 26.0, *)
enum SystemOSDGlass {
    static let material: Glass = resolve()

    private typealias Getter = @convention(thin) () -> Glass
    private static let logger = Logger(subsystem: "org.damon233.brighten", category: "OSDGlass")

    private static func resolve() -> Glass {
        // Validated against macOS 27.2.1: Glass is a single-field wrapper of
        // SwiftUI._Glass with the same observed 40-byte value representation.
        // Keep this compatibility bridge bounded to the observed OS generation.
        let fields = Array(Mirror(reflecting: Glass.regular).children)
        guard ProcessInfo.processInfo.operatingSystemVersion.majorVersion == 27,
              MemoryLayout<Glass>.size == 40,
              MemoryLayout<Glass>.stride == 40,
              MemoryLayout<Glass>.alignment == 8,
              fields.count == 1,
              fields[0].label == "base",
              String(reflecting: type(of: fields[0].value)) == "SwiftUI._Glass",
              let image = dlopen("/System/Library/Frameworks/SwiftUI.framework/SwiftUI", RTLD_NOW | RTLD_LOCAL)
        else {
            logger.info("Using public clear glass: unrecognized system glass layout")
            return .clear
        }
        defer { dlclose(image) }

        guard let regularAddress = dlsym(image, "$s7SwiftUI6_GlassV7regularACvgZ"),
              let controlCenterAddress = dlsym(image, "$s7SwiftUI6_GlassV13controlCenterACvgZ")
        else {
            logger.info("Using public clear glass: system getters unavailable")
            return .clear
        }

        let regular = unsafeBitCast(regularAddress, to: Getter.self)()
        guard regular == .regular else {
            logger.error("Using public clear glass: compatibility check failed")
            return .clear
        }
        let material = unsafeBitCast(controlCenterAddress, to: Getter.self)()
        logger.info("Using native Control Center glass variant")
        return material
    }
}
