import AppKit

/// Eine Fensteroberkante, auf der Büsi sitzen kann.
struct Platform {
    /// Fensternummer
    let id: Int
    /// Das Fenster ganz vorne – vermutlich das, in dem du gerade arbeitest
    let isFront: Bool
    var minX: CGFloat
    var maxX: CGFloat
    var y: CGFloat
    /// Linke Fensterkante – um mitzufahren, wenn das Fenster verschoben wird
    var anchorX: CGFloat
    /// Ganzes Fenster (für das Hochklettern an der Seitenkante)
    var winMinX: CGFloat = 0
    var winMaxX: CGFloat = 0
    var bottom: CGFloat = 0
    /// Ein Desktop-Widget (liegt vor Büsi, aber hinter allen Fenstern)
    var isWidget = false
}

/// Eine Fensterkante am Boden, hinter der man sich verstecken kann.
struct HideSpot {
    let edgeX: CGFloat
    /// Richtung ins Fenster hinein (+1 = Fenster liegt rechts der Kante)
    let dir: CGFloat
    let windowNumber: Int
}

/// Liest die Fenster der anderen Apps – nur Position und Grösse, keine Inhalte,
/// keine Titel. Dafür braucht es keine Berechtigungen.
final class DesktopWorld {
    private(set) var platforms: [Platform] = []
    private(set) var hideSpots: [HideSpot] = []
    private var lastScan: CFTimeInterval = 0

    /// Fensterliste neu einlesen, wenn das Intervall abgelaufen ist.
    func refresh(interval: CFTimeInterval, scale: CGFloat, force: Bool = false) {
        let now = CACurrentMediaTime()
        guard force || now - lastScan >= interval else { return }
        lastScan = now
        scan(scale: scale)
    }

    private func scan(scale: CGFloat) {
        platforms = []
        hideSpots = []
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]],
              let primary = NSScreen.screens.first else { return }
        let primaryTop = primary.frame.maxY
        let me = getpid()
        let headroom = 82 * scale
        let minWidth = 96 * scale
        var front: [NSRect] = []           // Fenster, die weiter vorne liegen
        var frontNumber: Int?              // vorderstes normales Fenster
        let widgetLayers = (Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)..<Int(CGWindowLevelForKey(.normalWindow))
        let widgetPID = DesktopWorld.widgetHostPID()
        // Widgets liegen auf derselben Ebene – sie verdecken sich gegenseitig (z. B. übereinander gestapelt)
        let widgetRects: [Int: NSRect] = Dictionary(uniqueKeysWithValues: list.compactMap { w in
            guard let pid = (w[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value, pid == widgetPID,
                  widgetLayers.contains(w[kCGWindowLayer as String] as? Int ?? 0),
                  let num = (w[kCGWindowNumber as String] as? NSNumber)?.intValue,
                  let bd = w[kCGWindowBounds as String] as? NSDictionary,
                  let b = CGRect(dictionaryRepresentation: bd as CFDictionary) else { return nil }
            return (num, NSRect(x: b.minX, y: primaryTop - b.maxY, width: b.width, height: b.height))
        })

        for w in list {
            let layer = w[kCGWindowLayer as String] as? Int ?? 0
            let pid = (w[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value ?? 0
            let isWidget = pid == widgetPID && widgetLayers.contains(layer)
            guard isWidget || (layer >= 0 && layer < Int(CGWindowLevelForKey(.dockWindow))) else { continue }
            guard pid != me else { continue }
            guard (w[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1 > 0.3,
                  let bd = w[kCGWindowBounds as String] as? NSDictionary,
                  let b = CGRect(dictionaryRepresentation: bd as CFDictionary) else { continue }
            let r = NSRect(x: b.minX, y: primaryTop - b.maxY, width: b.width, height: b.height)
            defer { front.append(r) }
            guard layer == 0 || isWidget, r.width >= 140, r.height >= 90,
                  let num = (w[kCGWindowNumber as String] as? NSNumber)?.intValue else { continue }
            if frontNumber == nil && !isWidget { frontNumber = num }
            let others = isWidget ? widgetRects.filter { $0.key != num }.map { $0.value } : []

            let top = r.maxY
            guard let screen = NSScreen.screens.first(where: {
                $0.frame.minY < top && $0.frame.maxY >= top && $0.frame.minX < r.maxX && $0.frame.maxX > r.minX
            }) else { continue }
            let vf = screen.visibleFrame
            let floor = DesktopWorld.floorFrame(screen).minY

            // Oberkante: genug Platz bis zur Menüleiste, nicht zu nah am Boden
            if top + headroom <= vf.maxY && top > vf.minY + 70 * scale {
                var segs: [(CGFloat, CGFloat)] = [(max(r.minX, screen.frame.minX), min(r.maxX, screen.frame.maxX))]
                for f in front + others where f.minY < top + headroom && f.maxY > top - 6 {
                    segs = subtract(segs, f.minX, f.maxX)
                }
                for sg in segs where sg.1 - sg.0 >= minWidth {
                    platforms.append(Platform(id: num, isFront: num == frontNumber, minX: sg.0, maxX: sg.1, y: top, anchorX: r.minX,
                                              winMinX: r.minX, winMaxX: r.maxX, bottom: r.minY, isWidget: isWidget))
                }
            }

            // Kanten am Boden zum Verstecken
            if r.minY <= floor + 30 * scale && r.maxY > floor + 120 * scale {
                let probeY = floor + 40 * scale
                for (edge, dir) in [(r.minX, CGFloat(1)), (r.maxX, CGFloat(-1))] {
                    guard edge > vf.minX + 110 * scale, edge < vf.maxX - 110 * scale else { continue }
                    let outside = P(edge - dir * 60 * scale, probeY)
                    let inside = P(edge + dir * 20 * scale, probeY)
                    if (front + others).contains(where: { $0.contains(outside) || $0.contains(inside) }) { continue }
                    hideSpots.append(HideSpot(edgeX: edge, dir: dir, windowNumber: num))
                }
            }
        }
    }

    private func subtract(_ segs: [(CGFloat, CGFloat)], _ a: CGFloat, _ b: CGFloat) -> [(CGFloat, CGFloat)] {
        var out: [(CGFloat, CGFloat)] = []
        for s in segs {
            if b <= s.0 || a >= s.1 { out.append(s); continue }
            if a > s.0 { out.append((s.0, a)) }
            if b < s.1 { out.append((b, s.1)) }
        }
        return out
    }

    // MARK: Widgets

    private static var widgetPIDCache: (CFTimeInterval, pid_t) = (-100, -1)

    /// Prozess, der die Desktop-Widgets zeichnet (Mitteilungszentrale) – nur die Nummer, keine Inhalte.
    static func widgetHostPID() -> pid_t {
        let now = CACurrentMediaTime()
        if now - widgetPIDCache.0 < 30 { return widgetPIDCache.1 }
        let pid = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.notificationcenterui").first?.processIdentifier ?? -1
        widgetPIDCache = (now, pid)
        return pid
    }

    // MARK: Bildschirme

    /// Bildschirm, auf dem ein Punkt liegt – sonst der nächstgelegene.
    static func screen(at p: CGPoint) -> NSScreen? {
        if let s = NSScreen.screens.first(where: { $0.frame.contains(p) }) { return s }
        return NSScreen.screens.min { dist($0.frame, p) < dist($1.frame, p) }
    }

    private static func dist(_ r: NSRect, _ p: CGPoint) -> CGFloat {
        let dx = max(r.minX - p.x, 0, p.x - r.maxX)
        let dy = max(r.minY - p.y, 0, p.y - r.maxY)
        return hypot(dx, dy)
    }

    // MARK: Boden & Dock

    /// Fensternummer, unter der das Dock als Plattform geführt wird
    static let dockID = -1
    /// Liegebrett des Katzenbaums (ein Gegenstand, kein Fenster)
    static let treeID = -2

    /// Bereich, in dem Büsi lebt: unten bis an den Bildschirmrand (das Dock ist eine Stufe darauf).
    /// Füllt das Dock fast die ganze Breite (z. B. auf dem Laptop), läuft sie einfach oben darauf.
    static func floorFrame(_ s: NSScreen) -> NSRect {
        var r = s.visibleFrame
        if dockPlatform(s) != nil {
            r.size.height += r.minY - s.frame.minY
            r.origin.y = s.frame.minY
        }
        return r
    }

    /// Das Dock als Plattform – die Breite wird aus der Anzahl Symbole geschätzt.
    static func dockPlatform(_ s: NSScreen) -> Platform? {
        guard dockAtBottom(s) else { return nil }
        let w = min(dockWidth(), s.frame.width - 20)
        let inset: CGFloat = 12
        let minX = s.frame.midX - w / 2 + inset, maxX = s.frame.midX + w / 2 - inset
        // Als Stufe nur, wenn daneben genug Boden bleibt
        guard max(minX - s.frame.minX, s.frame.maxX - maxX) >= 160 else { return nil }
        return Platform(id: dockID, isFront: false, minX: minX, maxX: maxX, y: s.visibleFrame.minY, anchorX: minX)
    }

    private static var dockCache: (CFTimeInterval, CGFloat) = (-100, 0)

    /// Geschätzte Breite des Docks: Symbole × Kachelgrösse, plus Trenner und Rand.
    static func dockWidth() -> CGFloat {
        let now = CACurrentMediaTime()
        if now - dockCache.0 < 10 { return dockCache.1 }
        let d = UserDefaults(suiteName: "com.apple.dock")
        let tile = CGFloat(d?.object(forKey: "tilesize") as? Double ?? 48)
        let apps = (d?.array(forKey: "persistent-apps") as? [[String: Any]]) ?? []
        let others = (d?.array(forKey: "persistent-others") as? [[String: Any]]) ?? []
        let recents = (d?.array(forKey: "recent-apps") as? [[String: Any]]) ?? []
        let showRecents = d?.object(forKey: "show-recents") as? Bool ?? true
        func bid(_ e: [String: Any]) -> String? { (e["tile-data"] as? [String: Any])?["bundle-identifier"] as? String }
        let pinned = Set(apps.compactMap(bid))
        let running = Set(NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { $0.bundleIdentifier }
            .filter { !pinned.contains($0) && $0 != "com.apple.finder" })
        var section = running.count
        if showRecents {
            section += min(3, recents.compactMap(bid).filter { !pinned.contains($0) && !running.contains($0) }.count)
        }
        let icons = CGFloat(1 + apps.count + section + others.count + 1)   // Finder … Papierkorb
        let separators: CGFloat = section > 0 ? 2 : 1
        let w = icons * tile * 1.1 + separators * tile * 0.5 + tile * 0.3
        dockCache = (now, w)
        return w
    }

    /// Steht das Dock unten auf diesem Bildschirm (und ist sichtbar)?
    static func dockAtBottom(_ s: NSScreen) -> Bool {
        s.visibleFrame.minY - s.frame.minY > 20
    }
}

/// Der rote Laserpunkt – oder eine Federangel – folgt dem Mauszeiger.
final class LaserPointer {
    enum Style { case dot, wand }
    private let panel: CatPanel
    private let view: LaserView
    private(set) var isOn = false
    private(set) var style = Style.dot
    private var sway: CGFloat = 0, swayV: CGFloat = 0, lastX: CGFloat = 0
    var name: String { style == .dot ? "Laserpunkt" : "Federangel" }
    private var lastMouse = NSPoint.zero
    private var lastMove: CFTimeInterval = 0
    private var startedAt: CFTimeInterval = 0

    init() {
        panel = CatPanel(size: NSSize(width: 70, height: 90))
        panel.ignoresMouseEvents = true
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
        view = LaserView(frame: NSRect(x: 0, y: 0, width: 70, height: 90))
        view.wantsLayer = true
        panel.contentView = view
    }

    /// Wo Büsi hinjagt: der Punkt bzw. die Feder unter dem Zeiger
    var point: CGPoint? {
        guard isOn else { return nil }
        let m = NSEvent.mouseLocation
        return style == .dot ? m : P(m.x + sway * 30, m.y - 52)
    }

    func setOn(_ on: Bool, style s: Style = .dot) {
        isOn = on
        if on { style = s; view.wand = s == .wand; sway = 0; swayV = 0; lastX = NSEvent.mouseLocation.x }
        if on {
            lastMove = CACurrentMediaTime()
            startedAt = lastMove
            update()
            panel.orderFrontRegardless()
        } else {
            panel.orderOut(nil)
        }
    }

    /// Läuft mit der Animationsschleife. Geht nach zwei Minuten oder 30 s Stillstand von selbst aus.
    func update() {
        guard isOn else { return }
        let m = NSEvent.mouseLocation
        let now = CACurrentMediaTime()
        if m != lastMouse { lastMouse = m; lastMove = now }
        if now - lastMove > 30 || now - startedAt > 120 { setOn(false); return }
        // Feder pendelt hinter der Bewegung her
        let dx = m.x - lastX
        lastX = m.x
        swayV += (-sway * 40 - dx * 0.9 - swayV * 3.5) / 60
        sway = clamp(sway + swayV / 60 * 4, -0.9, 0.9)
        view.sway = sway
        let oy: CGFloat = style == .dot ? 45 : 82
        panel.setFrameOrigin(NSPoint(x: (m.x - 35).rounded(), y: (m.y - oy).rounded()))
        view.pulse = 0.5 + 0.5 * sin(CGFloat(now) * 9)
        view.needsDisplay = true
    }
}

private final class LaserView: NSView {
    var pulse: CGFloat = 0
    var wand = false
    var sway: CGFloat = 0
    override var isOpaque: Bool { false }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        layer?.contentsFormat = .RGBA8Uint
    }
    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.clear(bounds)
        if wand {
            ItemRenderer.drawWand(ctx, top: P(bounds.midX, bounds.height - 8), sway: sway)
        } else {
            ItemRenderer.drawLaser(ctx, at: P(bounds.midX, bounds.midY), pulse: pulse)
        }
    }
}
