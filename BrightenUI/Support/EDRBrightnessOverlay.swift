import AppKit
import BrightenCore
import CoreGraphics
import Metal
import QuartzCore

/// Borderless surfaces must never become input targets, including when ordered
/// above fullscreen applications at the shielding level.
@MainActor
final class DisplayEffectsPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class EDRBrightnessOverlay {
    @MainActor private final class Surface {
        let uuid: String
        let generation = UUID()
        let window: DisplayEffectsPanel
        let layer: CAMetalLayer
        var factor: Double
        var timer: Timer?
        var pending = 0
        var needsRender = false
        var revealed = false
        var warmupStartedAt: Date?
        var hasActiveHeadroom = false
        var activationFailed = false

        init(uuid: String, window: DisplayEffectsPanel, layer: CAMetalLayer, factor: Double) {
            self.uuid = uuid
            self.window = window
            self.layer = layer
            self.factor = factor
            if factor > 1 { warmupStartedAt = Date() }
        }

        @MainActor func close() {
            timer?.invalidate()
            timer = nil
            window.alphaValue = 0
            window.orderOut(nil)
            window.close()
        }

        isolated deinit { close() }
    }

    private var surfaces: [UInt32: Surface] = [:]
    private let device = MTLCreateSystemDefaultDevice()
    private lazy var commandQueue = device?.makeCommandQueue()
    var ownedDisplayIDs: Set<UInt32> { Set(surfaces.keys) }

    func setFactor(_ factor: Double, for id: UInt32) throws {
        guard factor.isFinite, factor >= 1 else { throw DisplayEffectsError.invalidInput }
        if factor == 1, surfaces[id] == nil { return }
        guard let uuid = DisplayEffectsIdentity.uuid(for: id),
              CGDisplayIsBuiltin(id) != 0,
              let screen = DisplayEffectsIdentity.screen(for: id),
              DisplayEffectsPolicy.hdrReady(preference: true, potential: Double(screen.maximumPotentialExtendedDynamicRangeColorComponentValue)) else {
            remove(for: id)
            throw DisplayEffectsError.unavailable(L10n.text("The EDR overlay requires a supported built-in display."))
        }
        if let existing = surfaces[id], existing.uuid != uuid {
            remove(for: id)
            throw DisplayEffectsError.displayChanged
        }
        if surfaces[id] == nil {
            try makeSurface(for: id, uuid: uuid, screen: screen, factor: factor)
        }
        guard let surface = surfaces[id] else { throw DisplayEffectsError.unavailable(L10n.text("The EDR surface could not be created.")) }
        if factor == 1 {
            surface.warmupStartedAt = nil
            surface.hasActiveHeadroom = false
            surface.activationFailed = false
        } else {
            guard !surface.activationFailed else {
                throw DisplayEffectsError.unavailable(L10n.text("The display did not provide EDR headroom within two seconds."))
            }
            if surface.factor == 1 {
                surface.warmupStartedAt = Date()
                surface.hasActiveHeadroom = false
            }
        }
        surface.factor = factor
        do { try render(for: id) }
        catch { remove(for: id); throw error }
    }

    func remove(for id: UInt32) {
        // These are our own windows, so they can always be closed, including
        // after disconnection. No display API is called using a stale ID.
        surfaces.removeValue(forKey: id)?.close()
    }

    private func makeSurface(for id: UInt32, uuid: String, screen: NSScreen, factor: Double) throws {
        guard let device, commandQueue != nil else {
            throw DisplayEffectsError.unavailable(L10n.text("Metal is unavailable for the EDR overlay."))
        }
        let window = DisplayEffectsIdentity.makePanel(screen: screen)
        window.alphaValue = 0
        let layer = CAMetalLayer()
        layer.device = device
        layer.pixelFormat = .rgba16Float
        layer.colorspace = CGColorSpace(name: CGColorSpace.extendedLinearSRGB)
        layer.wantsExtendedDynamicRangeContent = true
        layer.isOpaque = false
        layer.frame = CGRect(origin: .zero, size: screen.frame.size)
        layer.drawableSize = CGSize(width: 1, height: 1)
        layer.maximumDrawableCount = 3
        layer.allowsNextDrawableTimeout = true
        layer.compositingFilter = "multiply"
        let host = NSView(frame: CGRect(origin: .zero, size: screen.frame.size))
        host.wantsLayer = true
        host.layer = layer
        window.contentView = host
        let surface = Surface(uuid: uuid, window: window, layer: layer, factor: factor)
        surfaces[id] = surface
        // An invisible window participates in composition before the first EDR
        // frame. Reveal only after its first GPU frame completes; no timed
        // fallback can reveal an unrendered surface.
        window.orderFrontRegardless()
        let timer = Timer(timeInterval: 0.2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                do { try self?.render(for: id) }
                catch { self?.remove(for: id) }
            }
        }
        surface.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func render(for id: UInt32) throws {
        guard let surface = surfaces[id] else { return }
        guard DisplayEffectsIdentity.uuid(for: id) == surface.uuid,
              let screen = DisplayEffectsIdentity.screen(for: id) else {
            remove(for: id)
            throw DisplayEffectsError.displayChanged
        }
        if surface.window.frame != screen.frame {
            surface.window.setFrame(screen.frame, display: true)
            surface.layer.frame = CGRect(origin: .zero, size: screen.frame.size)
        }
        // With a three-drawable pool, leaving one slot free prevents our own
        // continuous updates from exhausting nextDrawable's drawable pool.
        guard surface.pending < 2 else { surface.needsRender = true; return }
        guard let commandQueue, let command = commandQueue.makeCommandBuffer(),
              let drawable = surface.layer.nextDrawable() else {
            throw DisplayEffectsError.unavailable(L10n.text("Metal could not create an EDR frame."))
        }
        let descriptor = MTLRenderPassDescriptor()
        descriptor.colorAttachments[0].texture = drawable.texture
        descriptor.colorAttachments[0].loadAction = .clear
        descriptor.colorAttachments[0].storeAction = .store
        let dynamicHeadroom = Double(screen.maximumExtendedDynamicRangeColorComponentValue)
        let potential = Double(screen.maximumPotentialExtendedDynamicRangeColorComponentValue)
        if surface.factor > 1, dynamicHeadroom.isFinite, dynamicHeadroom > 1 { surface.hasActiveHeadroom = true }
        let warmingUp = !surface.hasActiveHeadroom
            && surface.warmupStartedAt.map { Date().timeIntervalSince($0) < 2 } == true
        let factor: Double
        if let bounded = DisplayEffectsPolicy.edrFactor(requested: surface.factor, current: dynamicHeadroom,
                                                       potential: potential, warmingUp: warmingUp) {
            factor = bounded
        } else {
            // Do not tear down/recreate the sole EDR requesting context during
            // warmup. On timeout or lost headroom, leave the same surface neutral
            // and report failure on the next synchronous apply from the caller.
            surface.activationFailed = true
            surface.factor = 1
            factor = 1
        }
        descriptor.colorAttachments[0].clearColor = MTLClearColor(red: factor, green: factor, blue: factor, alpha: 1)
        guard let encoder = command.makeRenderCommandEncoder(descriptor: descriptor) else {
            throw DisplayEffectsError.unavailable(L10n.text("Metal could not encode an EDR frame."))
        }
        encoder.endEncoding()
        surface.pending += 1
        surface.needsRender = false
        let generation = surface.generation
        drawable.addPresentedHandler { [weak self] _ in
            Task { @MainActor in
                guard let self, let current = self.surfaces[id], current.generation == generation else { return }
                guard DisplayEffectsIdentity.uuid(for: id) == current.uuid else { self.remove(for: id); return }
                current.pending = max(0, current.pending - 1)
                if current.needsRender {
                    do { try self.render(for: id) }
                    catch { self.remove(for: id) }
                }
            }
        }
        if !surface.revealed {
            command.addCompletedHandler { [weak self] completed in
                let succeeded = completed.status == .completed
                Task { @MainActor in
                    guard let self, let current = self.surfaces[id], current.generation == generation else { return }
                    guard succeeded, DisplayEffectsIdentity.uuid(for: id) == current.uuid else { self.remove(for: id); return }
                    if !current.revealed {
                        current.revealed = true
                        current.window.alphaValue = 1
                    }
                }
            }
        }
        command.present(drawable)
        command.commit()
    }
}
