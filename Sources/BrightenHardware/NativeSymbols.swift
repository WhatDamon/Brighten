import CoreFoundation
import Darwin
import IOKit
import Foundation
import ApplicationServices

final class NativeSymbols {
    typealias AVCreate = @convention(c) (CFAllocator?, io_service_t) -> Unmanaged<CFTypeRef>?
    typealias AVTransfer = @convention(c) (CFTypeRef, UInt32, UInt32, UnsafeMutableRawPointer, UInt32) -> IOReturn
    typealias DisplayInfo = @convention(c) (UInt32) -> Unmanaged<CFDictionary>?
    typealias GetBrightness = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
    typealias SetBrightness = @convention(c) (UInt32, Float) -> Int32
    typealias BrightnessChange = @convention(c) (
        UnsafeMutableRawPointer?, UInt32, UnsafeMutableRawPointer?, UnsafeRawPointer?, UnsafeRawPointer?
    ) -> Void
    typealias RegisterBrightnessChange = @convention(c) (UInt32, UInt32, BrightnessChange) -> Int32
    typealias UnregisterBrightnessChange = @convention(c) (UInt32, UInt32) -> Int32

    let avCreate: AVCreate?
    let avRead: AVTransfer?
    let avWrite: AVTransfer?
    let displayInfo: DisplayInfo?
    let getBrightness: GetBrightness?
    let setBrightness: SetBrightness?
    let registerBrightnessChange: RegisterBrightnessChange?
    let unregisterBrightnessChange: UnregisterBrightnessChange?
    private let images: [UnsafeMutableRawPointer]

    init() {
        let io = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW | RTLD_LOCAL)
        let core = dlopen("/System/Library/Frameworks/CoreDisplay.framework/CoreDisplay", RTLD_NOW | RTLD_LOCAL)
        let display = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW | RTLD_LOCAL)
        images = [io, core, display].compactMap { $0 }
        avCreate = Self.load(io, "IOAVServiceCreateWithService", as: AVCreate.self)
        avRead = Self.load(io, "IOAVServiceReadI2C", as: AVTransfer.self)
        avWrite = Self.load(io, "IOAVServiceWriteI2C", as: AVTransfer.self)
        displayInfo = Self.load(core, "CoreDisplay_DisplayCreateInfoDictionary", as: DisplayInfo.self)
        getBrightness = Self.load(display, "DisplayServicesGetBrightness", as: GetBrightness.self)
        setBrightness = Self.load(display, "DisplayServicesSetBrightness", as: SetBrightness.self)
        registerBrightnessChange = Self.load(display, "DisplayServicesRegisterForBrightnessChangeNotifications", as: RegisterBrightnessChange.self)
        unregisterBrightnessChange = Self.load(display, "DisplayServicesUnregisterForBrightnessChangeNotifications", as: UnregisterBrightnessChange.self)
    }

    deinit { for image in images { dlclose(image) } }

    func info(for displayID: UInt32) -> [String: Any] {
        displayInfo?(displayID)?.takeRetainedValue() as? [String: Any] ?? [:]
    }

    func uuid(for displayID: UInt32) -> String? {
        guard let value = CGDisplayCreateUUIDFromDisplayID(displayID)?.takeRetainedValue() else { return nil }
        return CFUUIDCreateString(nil, value) as String
    }

    private static func load<T>(_ image: UnsafeMutableRawPointer?, _ name: String, as type: T.Type) -> T? {
        guard let image, let symbol = dlsym(image, name) else { return nil }
        return unsafeBitCast(symbol, to: type)
    }
}
