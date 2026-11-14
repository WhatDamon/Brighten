import Darwin
import Foundation
import OSLog
import SwiftUI

/// The only boundary that invokes private Swift glass getters. OSD views consume
/// one cached result, including its public fallback and diagnostic status.
@available(macOS 26.0, *)
@MainActor
enum SystemOSDGlass {
    static var material: Glass { resolution.material }
    static var diagnosticDescription: String { resolution.backend.description }

    private static let resolution: Resolution = {
        let fields = Array(Mirror(reflecting: Glass.regular).children)
        let layout = Layout(
            size: MemoryLayout<Glass>.size, stride: MemoryLayout<Glass>.stride,
            alignment: MemoryLayout<Glass>.alignment, fieldCount: fields.count,
            fieldName: fields.first?.label,
            fieldType: fields.first.map { String(reflecting: type(of: $0.value)) }
        )
        let result = resolve(
            majorVersion: ProcessInfo.processInfo.operatingSystemVersion.majorVersion,
            layout: layout,
            privateMaterialDisabled: ProcessInfo.processInfo.environment["BRIGHTEN_DISABLE_PRIVATE_OSD_GLASS"] == "1",
            loadImage: loadImage
        )
        Logger(subsystem: "org.damon233.brighten", category: "OSDGlass")
            .info("OSD glass: \(result.backend.description, privacy: .public)")
        return result
    }()

    struct Layout: Equatable {
        let size: Int
        let stride: Int
        let alignment: Int
        let fieldCount: Int
        let fieldName: String?
        let fieldType: String?

        var isRecognized: Bool {
            self == Layout(size: 40, stride: 40, alignment: 8,
                           fieldCount: 1, fieldName: "base", fieldType: "SwiftUI._Glass")
        }
    }

    enum FallbackReason: String {
        case disabled = "private material disabled by environment"
        case unsupportedOS = "unvalidated OS generation"
        case incompatibleLayout = "unrecognized Glass layout"
        case imagesUnavailable = "framework images unavailable"
        case symbolsUnavailable = "getter pair unavailable"
        case regularMismatch = "private regular does not match public regular"
    }

    enum Backend: Equatable {
        case controlCenter(image: String)
        case publicFallback(FallbackReason)

        var description: String {
            switch self {
            case .controlCenter(let image): "Control Center (\(image))"
            case .publicFallback(let reason): "public tinted Clear (\(reason.rawValue))"
            }
        }
    }

    struct Image {
        let regular: (() -> Glass)?
        let controlCenter: (() -> Glass)?
        // Keep the supplying framework loaded for as long as its Glass value.
        let owner: AnyObject?

        init(regular: (() -> Glass)?, controlCenter: (() -> Glass)?, owner: AnyObject? = nil) {
            self.regular = regular
            self.controlCenter = controlCenter
            self.owner = owner
        }
    }

    struct Resolution {
        let material: Glass
        let backend: Backend
        private let image: Image?

        init(material: Glass, backend: Backend, image: Image? = nil) {
            self.material = material
            self.backend = backend
            self.image = image
        }
    }

    static func resolve(
        majorVersion: Int, layout: Layout, privateMaterialDisabled: Bool = false,
        loadImage: @MainActor (String) -> Image?
    ) -> Resolution {
        func fallback(_ reason: FallbackReason) -> Resolution {
            // All three glass OSDs use white content. Clear needs a dark tint
            // for legibility over bright wallpaper, including in light mode.
            Resolution(material: .clear.tint(.black.opacity(majorVersion >= 27 ? 0.4 : 0.5)),
                       backend: .publicFallback(reason))
        }
        guard !privateMaterialDisabled else { return fallback(.disabled) }
        // Only the macOS 27 representation has been runtime-validated. The
        // older Material._GlassVariant bridge and future OSes fail closed.
        guard majorVersion == 27 else { return fallback(.unsupportedOS) }
        guard layout.isRecognized else { return fallback(.incompatibleLayout) }

        let paths = [
            "/System/Library/Frameworks/SwiftUICore.framework/SwiftUICore",
            "/System/Library/Frameworks/SwiftUI.framework/SwiftUI"
        ]
        var reason = FallbackReason.imagesUnavailable
        for path in paths {
            guard let image = loadImage(path) else { continue }
            guard let regular = image.regular, let controlCenter = image.controlCenter else {
                if reason != .regularMismatch { reason = .symbolsUnavailable }
                continue
            }
            // This checks a known getter before invoking the private variant;
            // it narrows ABI risk, but cannot catch an invalid native call.
            guard regular() == .regular else {
                reason = .regularMismatch
                continue
            }
            return Resolution(material: controlCenter(), backend: .controlCenter(image: path), image: image)
        }
        return fallback(reason)
    }

    private typealias Getter = @convention(thin) () -> Glass

    private static func loadImage(_ path: String) -> Image? {
        guard let owner = OSDGlassImageHandle(path: path) else { return nil }
        func getter(_ symbol: String) -> (() -> Glass)? {
            guard let address = dlsym(owner.handle, symbol) else { return nil }
            let function = unsafeBitCast(address, to: Getter.self)
            return { function() }
        }
        return Image(
            regular: getter("$s7SwiftUI6_GlassV7regularACvgZ"),
            controlCenter: getter("$s7SwiftUI6_GlassV13controlCenterACvgZ"),
            owner: owner
        )
    }
}

private final class OSDGlassImageHandle {
    let handle: UnsafeMutableRawPointer

    init?(path: String) {
        guard let handle = dlopen(path, RTLD_NOW | RTLD_LOCAL) else { return nil }
        self.handle = handle
    }

    deinit { dlclose(handle) }
}
