import AppKit
import SwiftUI

/// Public AppKit drawing keeps the track and thumb aligned on macOS 14–15. NSSlider
/// retains tracking, focus, keyboard input, and its native accessibility role.
struct LegacyBrightnessSlider: NSViewRepresentable {
    @Binding var value: Double
    let maximum: Double
    let label: String
    @Environment(\.isEnabled) private var isEnabled

    func makeCoordinator() -> Coordinator { Coordinator(value: $value) }

    func makeNSView(context: Context) -> NSSlider {
        let slider = SolidThumbSlider()
        slider.cell = BrightnessSliderCell()
        slider.sliderType = .linear
        slider.isVertical = false
        slider.controlSize = .small
        slider.isContinuous = true
        slider.target = context.coordinator
        slider.action = #selector(Coordinator.valueChanged(_:))
        slider.setContentHuggingPriority(.defaultLow, for: .horizontal)
        return slider
    }

    func updateNSView(_ slider: NSSlider, context: Context) {
        context.coordinator.value = $value
        slider.minValue = 0
        slider.maxValue = maximum
        slider.doubleValue = value
        slider.isEnabled = isEnabled
        slider.setAccessibilityLabel(label)
        slider.setAccessibilityValueDescription(value.formatted(.percent.precision(.fractionLength(0))))
        slider.needsDisplay = true
    }

    @MainActor
    final class Coordinator: NSObject {
        var value: Binding<Double>

        init(value: Binding<Double>) { self.value = value }

        @objc func valueChanged(_ sender: NSSlider) {
            guard sender.isEnabled else { return }
            value.wrappedValue = sender.doubleValue
            sender.setAccessibilityValueDescription(sender.doubleValue.formatted(.percent.precision(.fractionLength(0))))
        }
    }
}

private final class SolidThumbSlider: NSSlider {
    // The thumb must remain opaque over the popover's vibrant material.
    override var allowsVibrancy: Bool { false }
}

final class BrightnessSliderCell: NSSliderCell {
    override func drawBar(inside rect: NSRect, flipped: Bool) {
        let knob = knobRect(flipped: flipped)
        let bar = controlView == nil ? rect : barRect(flipped: flipped)
        let inset = knob.width / 2
        // Native tracking moves the knob's center between these endpoints.
        // Draw only that travel, so no blue tail protrudes beyond the thumb.
        let track = NSRect(x: bar.minX + inset, y: bar.midY - 2,
                           width: max(0, bar.width - inset * 2), height: 4)
        let background = NSBezierPath(roundedRect: track, xRadius: 2, yRadius: 2)
        NSColor.labelColor.withAlphaComponent(isEnabled ? 0.18 : 0.09).setFill()
        background.fill()
        let position = min(track.maxX, max(track.minX, knob.midX))
        let isRightToLeft = controlView?.userInterfaceLayoutDirection == .rightToLeft
        let filled = NSRect(x: isRightToLeft ? position : track.minX, y: track.minY,
                            width: isRightToLeft ? track.maxX - position : position - track.minX,
                            height: track.height)
        NSColor.controlAccentColor.withAlphaComponent(isEnabled ? 1 : 0.35).setFill()
        NSBezierPath(roundedRect: filled, xRadius: 2, yRadius: 2).fill()
    }

    override func drawKnob(_ knobRect: NSRect) {
        // The native drawing allocation includes effects and can be taller or
        // wider than the visible thumb. Keep its native horizontal position and
        // hit area, but center the visible circle on the shared track axis.
        let diameter = max(0, min(16, min(knobRect.width, knobRect.height) - 1))
        let centerY = controlView.map { barRect(flipped: $0.isFlipped).midY } ?? knobRect.midY
        let rect = NSRect(x: knobRect.midX - diameter / 2, y: centerY - diameter / 2,
                          width: diameter, height: diameter)
        let thumb = NSBezierPath(ovalIn: rect)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.2)
        shadow.shadowOffset = NSSize(width: 0, height: -0.5)
        shadow.shadowBlurRadius = 2
        shadow.set()
        let white: CGFloat = !isEnabled ? 0.82 : (isHighlighted ? 0.94 : 1)
        NSColor(white: white, alpha: 1).setFill()
        thumb.fill()
        NSGraphicsContext.restoreGraphicsState()
        NSColor.black.withAlphaComponent(isEnabled ? 0.18 : 0.1).setStroke()
        thumb.lineWidth = 0.5
        thumb.stroke()
    }
}
