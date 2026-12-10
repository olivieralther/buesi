import AppKit

/// Desktop Engine: ein kleines, randloses, transparentes Fenster, das mit Büsi mitwandert.
/// Es wird nie aktiv/Key und nimmt keiner App den Fokus weg.
/// Klicks auf transparente Pixel gehen an die Fenster dahinter durch.
final class CatPanel: NSPanel {
    init(size: NSSize) {
        super.init(contentRect: NSRect(origin: .zero, size: size),
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovable = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        becomesKeyOnlyIfNeeded = true
        // Auf allen Spaces, aber nicht über Vollbild-Apps (kein .fullScreenAuxiliary)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        animationBehavior = .none
        colorSpace = .sRGB          // 8-Bit-Puffer statt erweitertem Farbraum – spart CPU
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Büsi lebt auf dem Schreibtisch: über den Symbolen, hinter den Fenstern.
    func setDesktopLevel() {
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
    }
}

/// Animation Engine (Darstellung) + Interaction Engine (Maus).
final class CatView: NSView {
    weak var controller: CatController?

    private var mouseDownAt: NSPoint?
    private var dragging = false

    override var isFlipped: Bool { false }
    override var isOpaque: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        layer?.contentsFormat = .RGBA8Uint
    }

    private var bitmap: CGContext?
    private var nsContext: NSGraphicsContext?

    /// Zeichnet direkt in einen eigenen 8-Bit-Puffer und übergibt ihn als Layer-Inhalt.
    /// Spart den Umweg über AppKits Display-Listen (deutlich weniger CPU pro Bild).
    func present() {
        guard let controller = controller, let layer = layer else { return }
        let scale = window?.backingScaleFactor ?? 2
        let w = Int((bounds.width * scale).rounded()), h = Int((bounds.height * scale).rounded())
        guard w > 0, h > 0 else { return }
        if bitmap == nil || bitmap!.width != w || bitmap!.height != h {
            bitmap = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                               space: CGColorSpace(name: CGColorSpace.sRGB)!,
                               bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
            nsContext = bitmap.map { NSGraphicsContext(cgContext: $0, flipped: false) }
        }
        guard let ctx = bitmap else { return }
        ctx.saveGState()
        ctx.scaleBy(x: scale, y: scale)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = nsContext       // für Text (Sprechblasen)
        controller.render(in: ctx, bounds: bounds)
        NSGraphicsContext.restoreGraphicsState()
        ctx.restoreGState()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.contentsScale = scale
        layer.contents = ctx.makeImage()
        CATransaction.commit()
    }

    override func mouseDown(with event: NSEvent) {
        mouseDownAt = NSEvent.mouseLocation
        dragging = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = mouseDownAt else { return }
        let m = NSEvent.mouseLocation
        if !dragging && hypot(m.x - start.x, m.y - start.y) > 4 {
            dragging = true
            controller?.beginHold(mouse: start)
        }
        if dragging { controller?.dragHold(mouse: m) }
    }

    override func mouseUp(with event: NSEvent) {
        if dragging { controller?.endHold() } else { controller?.pet() }
        dragging = false
        mouseDownAt = nil
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        controller?.contextMenu()
    }
}
