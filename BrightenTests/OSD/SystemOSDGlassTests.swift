import Foundation
import SwiftUI
import Testing
@testable import BrightenUI

@MainActor
struct SystemOSDGlassTests {
    @available(macOS 26.0, *)
    private var observedLayout: SystemOSDGlass.Layout {
        .init(size: 40, stride: 40, alignment: 8,
              fieldCount: 1, fieldName: "base", fieldType: "SwiftUI._Glass")
    }

    @Test func unsupportedOSVersionsNeverLoadPrivateCode() {
        guard #available(macOS 26.0, *) else { return }
        for major in [14, 15, 26, 28] {
            let result = SystemOSDGlass.resolve(majorVersion: major, layout: observedLayout) { _ in
                Issue.record("Unsupported OS must not load private code")
                return nil
            }
            #expect(result.backend == .publicFallback(.unsupportedOS))
            #expect(result.material == .clear.tint(.black.opacity(major >= 27 ? 0.4 : 0.5)))
        }
    }

    @Test func disablingPrivateGlassBypassesAllPrivateCode() {
        guard #available(macOS 26.0, *) else { return }
        let result = SystemOSDGlass.resolve(
            majorVersion: 27, layout: observedLayout, privateMaterialDisabled: true
        ) { _ in
            Issue.record("Disabled bridge must not load private code")
            return nil
        }
        #expect(result.backend == .publicFallback(.disabled))
        #expect(result.material == .clear.tint(.black.opacity(0.4)))
    }

    @Test func changedValueLayoutsNeverLoadPrivateCode() {
        guard #available(macOS 26.0, *) else { return }
        let layouts: [SystemOSDGlass.Layout] = [
            .init(size: 41, stride: 40, alignment: 8, fieldCount: 1, fieldName: "base", fieldType: "SwiftUI._Glass"),
            .init(size: 40, stride: 48, alignment: 8, fieldCount: 1, fieldName: "base", fieldType: "SwiftUI._Glass"),
            .init(size: 40, stride: 40, alignment: 16, fieldCount: 1, fieldName: "base", fieldType: "SwiftUI._Glass"),
            .init(size: 40, stride: 40, alignment: 8, fieldCount: 2, fieldName: "base", fieldType: "SwiftUI._Glass"),
            .init(size: 40, stride: 40, alignment: 8, fieldCount: 1, fieldName: "changed", fieldType: "SwiftUI._Glass"),
            .init(size: 40, stride: 40, alignment: 8, fieldCount: 1, fieldName: "base", fieldType: "SwiftUI.ChangedGlass")
        ]
        for layout in layouts {
            let result = SystemOSDGlass.resolve(majorVersion: 27, layout: layout) { _ in
                Issue.record("Unknown layout must not load private code")
                return nil
            }
            #expect(result.backend == .publicFallback(.incompatibleLayout))
        }
    }

    @Test func missingImagesProduceReadablePublicFallback() {
        guard #available(macOS 26.0, *) else { return }
        let result = SystemOSDGlass.resolve(majorVersion: 27, layout: observedLayout) { _ in nil }
        #expect(result.backend == .publicFallback(.imagesUnavailable))
        #expect(result.material == .clear.tint(.black.opacity(0.4)))
    }

    @Test func missingEitherSymbolNeverCallsAnyGetter() {
        guard #available(macOS 26.0, *) else { return }
        for missingRegular in [true, false] {
            let unexpected: () -> Glass = {
                Issue.record("Incomplete symbol pair must not be invoked")
                return .identity
            }
            let result = SystemOSDGlass.resolve(majorVersion: 27, layout: observedLayout) { _ in
                .init(regular: missingRegular ? nil : unexpected,
                      controlCenter: missingRegular ? unexpected : nil)
            }
            #expect(result.backend == .publicFallback(.symbolsUnavailable))
        }
    }

    @Test func mismatchedRegularNeverCallsControlCenterGetter() {
        guard #available(macOS 26.0, *) else { return }
        let result = SystemOSDGlass.resolve(majorVersion: 27, layout: observedLayout) { _ in
            .init(regular: { .clear }, controlCenter: {
                Issue.record("Failed ABI check must prevent Control Center invocation")
                return .identity
            })
        }
        #expect(result.backend == .publicFallback(.regularMismatch))
        #expect(result.material == .clear.tint(.black.opacity(0.4)))
    }

    @Test func secondImageCanSupplyTheMaterialWhenTheFirstIsIncomplete() {
        guard #available(macOS 26.0, *) else { return }
        var images: [String] = []
        let result = SystemOSDGlass.resolve(majorVersion: 27, layout: observedLayout) { path in
            images.append(path)
            if path.contains("SwiftUICore.framework") {
                return .init(regular: { .regular }, controlCenter: nil)
            }
            return .init(regular: { .regular }, controlCenter: { .identity })
        }
        #expect(images == [
            "/System/Library/Frameworks/SwiftUICore.framework/SwiftUICore",
            "/System/Library/Frameworks/SwiftUI.framework/SwiftUI"
        ])
        #expect(result.backend == .controlCenter(image: images[1]))
        #expect(result.material == .identity)
    }

    @Test func successfulPrivateResolutionStopsSearchingAndRetainsItsImage() {
        guard #available(macOS 26.0, *) else { return }
        weak var retainedOwner: AnyObject?
        var result: SystemOSDGlass.Resolution? = SystemOSDGlass.resolve(
            majorVersion: 27, layout: observedLayout
        ) { path in
            #expect(path == "/System/Library/Frameworks/SwiftUICore.framework/SwiftUICore")
            let owner = NSObject()
            retainedOwner = owner
            return .init(regular: { .regular }, controlCenter: { .identity }, owner: owner)
        }
        #expect(result?.material == .identity)
        #expect(retainedOwner != nil)
        result = nil
        #expect(retainedOwner == nil)
    }

    @Test func rejectedImagesAreReleasedAndTheNextImageIsChecked() {
        guard #available(macOS 26.0, *) else { return }
        weak var rejectedOwner: AnyObject?
        let result = SystemOSDGlass.resolve(majorVersion: 27, layout: observedLayout) { path in
            if path.contains("SwiftUICore.framework") {
                let owner = NSObject()
                rejectedOwner = owner
                return .init(regular: { .clear }, controlCenter: { .clear }, owner: owner)
            }
            return .init(regular: { .regular }, controlCenter: { .identity })
        }
        #expect(result.material == .identity)
        #expect(rejectedOwner == nil)
    }
}
