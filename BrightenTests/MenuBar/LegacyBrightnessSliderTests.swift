import AppKit
import SwiftUI
import Testing
@testable import BrightenUI

@MainActor
struct LegacyBrightnessSliderTests {
    @Test func fillFollowsNativeThumbTravelInBothLayoutDirections() throws {
        _ = NSApplication.shared
        for direction in [NSUserInterfaceLayoutDirection.leftToRight, .rightToLeft] {
            let slider = NSSlider(frame: NSRect(x: 0, y: 0, width: 180, height: 24))
            let cell = BrightnessSliderCell()
            slider.cell = cell
            slider.userInterfaceLayoutDirection = direction
            slider.controlSize = .small
            slider.minValue = 0
            slider.maxValue = 1
            slider.doubleValue = 0
            let start = cell.knobRect(flipped: slider.isFlipped).midX
            slider.doubleValue = 1
            let end = cell.knobRect(flipped: slider.isFlipped).midX
            for value in [0.0, 0.5, 1.0] {
                slider.doubleValue = value
                let bitmap = try makeBitmap(width: 180, height: 24)
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
                cell.drawBar(inside: cell.barRect(flipped: slider.isFlipped), flipped: slider.isFlipped)
                NSGraphicsContext.restoreGraphicsState()
                let row = Int(24 - cell.barRect(flipped: slider.isFlipped).midY)
                let filledPixels = (0..<180).filter {
                    (bitmap.colorAt(x: $0, y: row)?.alphaComponent ?? 0) > 0.9
                }.count
                #expect(abs(Double(filledPixels) - abs(end - start) * value) <= 2)
            }
        }
    }

    @Test func trackEndsAtTheNativeThumbCentersAndSharesTheirVerticalAxis() throws {
        _ = NSApplication.shared
        for width in [120, 180, 240] {
            let slider = NSSlider(frame: NSRect(x: 0, y: 0, width: width, height: 24))
            let cell = BrightnessSliderCell()
            slider.cell = cell
            slider.controlSize = .small
            slider.minValue = 0
            slider.maxValue = 1
            slider.doubleValue = 0
            let start = cell.knobRect(flipped: slider.isFlipped).midX
            slider.doubleValue = 1
            let end = cell.knobRect(flipped: slider.isFlipped).midX

            for value in [0.0, 0.5, 1.0] {
                slider.doubleValue = value
                let bitmap = try makeBitmap(width: width, height: 24)
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
                cell.drawBar(inside: cell.barRect(flipped: slider.isFlipped), flipped: slider.isFlipped)
                NSGraphicsContext.restoreGraphicsState()
                let bounds = try opaqueBounds(in: bitmap, threshold: 0.1)
                #expect(abs(bounds.minX - start) <= 1)
                #expect(abs(bounds.maxX - end) <= 1)
                #expect(abs(24 - bounds.midY - cell.barRect(flipped: slider.isFlipped).midY) <= 0.5)
            }
        }
    }

    @Test func thumbUsesTheTrackAxisWhenNativeDrawingRectIncludesUnevenEffectPadding() throws {
        _ = NSApplication.shared
        let slider = NSSlider(frame: NSRect(x: 0, y: 0, width: 52, height: 40))
        let cell = BrightnessSliderCell()
        slider.cell = cell
        slider.controlSize = .small
        let nativeDrawingRect = NSRect(x: 20, y: 10, width: 22, height: 28)
        let bitmap = try makeBitmap(width: 52, height: 40)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        cell.drawKnob(nativeDrawingRect)
        NSGraphicsContext.restoreGraphicsState()
        let bounds = try opaqueBounds(in: bitmap)
        #expect(abs(bounds.midX - nativeDrawingRect.midX) <= 0.5)
        #expect(abs(40 - bounds.midY - cell.barRect(flipped: slider.isFlipped).midY) <= 0.5)
    }

    @Test func nonSquareNativeKnobRectsStillDrawCompactCenteredCircles() throws {
        // Native drawing rects include room for effects and differ by OS.
        // A direct ovalIn: of these rects stretches the custom white thumb.
        for rect in [NSRect(x: 12, y: 4, width: 22, height: 28),
                     NSRect(x: 12, y: 4, width: 28, height: 16)] {
            let cell = BrightnessSliderCell()
            let bitmap = try #require(NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: 52, pixelsHigh: 40,
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
            cell.drawKnob(rect)
            NSGraphicsContext.restoreGraphicsState()
            var minX = 52, maxX = -1, minY = 40, maxY = -1
            for y in 0..<40 {
                for x in 0..<52 where (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0.9 {
                    minX = min(minX, x); maxX = max(maxX, x)
                    minY = min(minY, y); maxY = max(maxY, y)
                }
            }
            #expect(maxX >= minX && maxY >= minY)
            #expect(abs((maxX - minX) - (maxY - minY)) <= 1)
            #expect(maxX - minX + 1 <= 16)
            #expect(maxY - minY + 1 <= 16)
            #expect(abs(Double(minX + maxX + 1) / 2 - rect.midX) <= 0.5)
            // Bitmap rows have the opposite Y direction to AppKit drawing.
            #expect(abs(40 - Double(minY + maxY + 1) / 2 - rect.midY) <= 0.5)
        }
    }

    @Test func thumbHasAnOpaqueLightFillInBothAppearances() throws {
        for appearanceName in [NSAppearance.Name.aqua, .darkAqua] {
            let appearance = try #require(NSAppearance(named: appearanceName))
            let slider = NSSlider(frame: NSRect(x: 0, y: 0, width: 24, height: 24))
            let cell = BrightnessSliderCell()
            slider.cell = cell
            let bitmap = try #require(NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: 24, pixelsHigh: 24,
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
            appearance.performAsCurrentDrawingAppearance {
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
                cell.drawKnob(NSRect(x: 4, y: 4, width: 16, height: 16))
                NSGraphicsContext.restoreGraphicsState()
            }
            let center = try #require(bitmap.colorAt(x: 12, y: 12)?.usingColorSpace(.deviceRGB))
            #expect(center.alphaComponent > 0.99)
            #expect(center.redComponent > 0.95)
            #expect(center.greenComponent > 0.95)
            #expect(center.blueComponent > 0.95)
            #expect(try #require(bitmap.colorAt(x: 0, y: 0)).alphaComponent < 0.01)
        }
    }

    @Test func nativeActionsUpdateTheBindingAndExposeTheExtendedRange() throws {
        _ = NSApplication.shared
        var value = 1.5
        let root = LegacyBrightnessSlider(value: Binding(get: { value }, set: { value = $0 }),
                                          maximum: 2, label: "Test display brightness")
            .frame(width: 180, height: 24)
        let hosting = NSHostingController(rootView: root)
        let panel = NSPanel(contentViewController: hosting)
        defer { panel.close() }
        hosting.view.layoutSubtreeIfNeeded()
        let slider = try #require(findSlider(in: hosting.view))
        #expect(slider.minValue == 0)
        #expect(slider.maxValue == 2)
        #expect(slider.doubleValue == 1.5)
        #expect(slider.isContinuous)
        #expect(!slider.allowsVibrancy)
        #expect(slider.accessibilityLabel() == "Test display brightness")
        slider.doubleValue = 1.75
        #expect(slider.sendAction(slider.action, to: slider.target))
        #expect(value == 1.75)
    }

    @Test func disabledNativeControlCannotWriteTheBinding() throws {
        _ = NSApplication.shared
        var value = 0.5
        let root = LegacyBrightnessSlider(value: Binding(get: { value }, set: { value = $0 }),
                                          maximum: 1, label: "Test display brightness")
            .disabled(true)
            .frame(width: 180, height: 24)
        let hosting = NSHostingController(rootView: root)
        let panel = NSPanel(contentViewController: hosting)
        defer { panel.close() }
        hosting.view.layoutSubtreeIfNeeded()
        let slider = try #require(findSlider(in: hosting.view))
        #expect(!slider.isEnabled)
        slider.doubleValue = 0.8
        _ = slider.sendAction(slider.action, to: slider.target)
        #expect(value == 0.5)
    }

    private func findSlider(in view: NSView) -> NSSlider? {
        if let slider = view as? NSSlider { return slider }
        return view.subviews.lazy.compactMap { findSlider(in: $0) }.first
    }

    private func makeBitmap(width: Int, height: Int) throws -> NSBitmapImageRep {
        try #require(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
    }

    private func opaqueBounds(in bitmap: NSBitmapImageRep, threshold: CGFloat = 0.9) throws -> NSRect {
        var minX = bitmap.pixelsWide, minY = bitmap.pixelsHigh, maxX = -1, maxY = -1
        for y in 0..<bitmap.pixelsHigh {
            for x in 0..<bitmap.pixelsWide where (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) > threshold {
                minX = min(minX, x); maxX = max(maxX, x)
                minY = min(minY, y); maxY = max(maxY, y)
            }
        }
        try #require(maxX >= minX && maxY >= minY)
        return NSRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
    }
}
