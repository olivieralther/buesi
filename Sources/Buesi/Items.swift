import AppKit

/// Was Büsi über die Gegenstände auf dem Desktop wissen kann.
protocol CatWorld: AnyObject {
    func foodBowl() -> (x: CGFloat, y: CGFloat, amount: CGFloat)?
    /// Nächstes Spielzeug (Wollknäuel oder Spielzeugmaus) zu x
    func ball(near x: CGFloat) -> (x: CGFloat, y: CGFloat, vx: CGFloat)?
    /// Name des zuletzt gewählten Spielzeugs (fürs Profil)
    var toyName: String { get }
    /// Frisst bis zu `amount` aus dem Napf, gibt die tatsächlich gefressene Menge zurück.
    func eat(_ amount: CGFloat) -> CGFloat
    func kickBall(vx: CGFloat, vy: CGFloat)
    var hasGift: Bool { get }
    func placeGift(x: CGFloat, y: CGFloat, variant: Int)
    /// Position eines Gegenstands (nicht gerade in der Hand)
    func spot(_ kind: DesktopItem.Kind) -> (x: CGFloat, y: CGFloat)?
    /// Was am Boden steht und nicht überdeckt werden soll (Möbel, Napf, Geschenk)
    func obstacles() -> [(kind: DesktopItem.Kind, x: CGFloat, y: CGFloat)]
}

/// Lebensbereich des Bildschirms an einem Punkt – Boden ganz unten (Hauptbildschirm als Rückfall).
func visibleFrame(at pt: CGPoint) -> NSRect {
    let s = NSScreen.screens.first { $0.frame.contains(pt) } ?? NSScreen.screens.first
    return s.map { DesktopWorld.floorFrame($0) } ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
}

// MARK: - Gegenstand

final class DesktopItem {
    enum Kind: String, CaseIterable {
        case bowl, yarn, gift, mouse, box, ball, paper, fish, spring
        case feather, cork, hairTie, cap, catnip, pingpong, strawberry, pompom, dice, chestnut
        case bag, cushion, tree, pumpkin, fir, sunbeam
    }

    /// Wie sich ein Spielzeug bewegt
    struct Phys {
        var bounce: CGFloat = 0       // Rückprall
        var minBounce: CGFloat = 999  // ab dieser Fallgeschwindigkeit
        var friction: CGFloat = 1.5   // Bremsen am Boden
        var kickX: CGFloat = 1, kickY: CGFloat = 1
        var rolls = true              // dreht sich beim Rollen
        var drop: CGFloat = 50        // fällt aus dieser Höhe herein
        var jitter: CGFloat = 0       // springt beim Aufprall zufällig zur Seite
        var gravity: CGFloat = 1      // < 1: schwebt (Feder)
    }

    static func phys(_ k: Kind) -> Phys {
        switch k {
        case .yarn:   return Phys(bounce: 0.35, minBounce: 220, friction: 1.5, drop: 60)
        case .mouse:  return Phys(bounce: 0.2, minBounce: 300, friction: 2.4, kickX: 1.15, kickY: 0.5, drop: 40)
        case .ball:   return Phys(bounce: 0.62, minBounce: 110, friction: 0.8, kickX: 1.25, kickY: 1.2, drop: 120)
        case .paper:  return Phys(bounce: 0.3, minBounce: 160, friction: 2.2, kickX: 0.9, kickY: 1.3, drop: 70, jitter: 110)
        case .fish:   return Phys(bounce: 0.15, minBounce: 350, friction: 3.0, kickX: 1.3, kickY: 0.7, rolls: false, drop: 40)
        case .spring: return Phys(bounce: 0.78, minBounce: 70, friction: 1.1, kickX: 0.9, kickY: 1.7, rolls: false, drop: 100, jitter: 140)
        case .feather: return Phys(friction: 5, kickX: 0.45, kickY: 1.6, rolls: false, drop: 170, gravity: 0.1)
        case .cork:   return Phys(bounce: 0.4, minBounce: 150, friction: 1.6, kickX: 1.1, kickY: 0.9, rolls: false, drop: 60, jitter: 50)
        case .hairTie: return Phys(bounce: 0.6, minBounce: 90, friction: 1.0, kickX: 1.2, kickY: 1.3, drop: 80, jitter: 90)
        case .cap:    return Phys(bounce: 0.25, minBounce: 260, friction: 0.7, kickX: 1.4, kickY: 0.35, rolls: false, drop: 50)
        case .catnip: return Phys(bounce: 0.1, minBounce: 400, friction: 3.2, kickX: 0.8, kickY: 0.8, rolls: false, drop: 50)
        case .pingpong: return Phys(bounce: 0.86, minBounce: 50, friction: 0.6, kickX: 1.3, kickY: 1.5, drop: 140)
        case .strawberry: return Phys(bounce: 0.25, minBounce: 240, friction: 2.0, kickX: 1.0, kickY: 0.9, drop: 60)
        case .pompom: return Phys(bounce: 0.3, minBounce: 180, friction: 2.6, kickX: 0.9, kickY: 1.1, drop: 70)
        case .dice:   return Phys(bounce: 0.3, minBounce: 160, friction: 2.4, kickX: 1.0, kickY: 1.2, drop: 80, jitter: 70)
        case .chestnut: return Phys(bounce: 0.35, minBounce: 150, friction: 1.4, kickX: 1.1, kickY: 1.0, drop: 70, jitter: 60)
        default:      return Phys()
        }
    }

    let kind: Kind
    var x: CGFloat
    var y: CGFloat
    var vx: CGFloat = 0
    var vy: CGFloat = 0
    var angle: CGFloat = 0
    var amount: CGFloat
    var held = false {
        didSet { resting = false; untouched = 0 }
    }
    var dirty = true
    /// liegt ruhig am Boden – keine Physik nötig
    var resting = false
    /// Sekunden ohne Bewegung oder Berührung (Spielzeug & Napf verschwinden irgendwann von selbst)
    var untouched: CGFloat = 0
    /// blendet gerade aus
    var vanishing = false

    let panel: CatPanel
    let view: ItemView

    static func canvas(_ k: Kind) -> NSSize {
        switch k {
        case .bowl: return NSSize(width: 64, height: 30)
        case .yarn: return NSSize(width: 48, height: 40)
        case .gift: return NSSize(width: 40, height: 26)
        case .mouse: return NSSize(width: 44, height: 26)
        case .box: return NSSize(width: 132, height: 62)
        case .bag: return NSSize(width: 100, height: 60)
        case .cushion: return NSSize(width: 116, height: 30)
        case .tree: return NSSize(width: 124, height: 128)
        case .pumpkin: return NSSize(width: 100, height: 60)
        case .fir: return NSSize(width: 100, height: 120)
        case .sunbeam: return NSSize(width: 150, height: 84)
        case .ball, .paper: return NSSize(width: 40, height: 34)
        case .fish: return NSSize(width: 54, height: 30)
        case .spring: return NSSize(width: 40, height: 40)
        case .feather: return NSSize(width: 54, height: 30)
        case .cork, .catnip, .strawberry, .pompom, .chestnut: return NSSize(width: 38, height: 32)
        case .hairTie, .cap, .pingpong, .dice: return NSSize(width: 34, height: 28)
        }
    }
    static let groundOffset: CGFloat = 4
    static let yarnRadius: CGFloat = 11

    static func title(_ k: Kind) -> String {
        switch k {
        case .bowl: return "Futternapf"
        case .yarn: return "Wollknäuel"
        case .gift: return "Geschenk"
        case .mouse: return "Spielzeugmaus"
        case .box: return "Karton"
        case .ball: return "Glöckchenball"
        case .paper: return "Papierkugel"
        case .fish: return "Stofffisch"
        case .spring: return "Sprungfeder"
        case .feather: return "Feder"
        case .cork: return "Weinkorken"
        case .hairTie: return "Haargummi"
        case .cap: return "Kronkorken"
        case .catnip: return "Katzenminze-Kissen"
        case .pingpong: return "Pingpongball"
        case .strawberry: return "Plüsch-Erdbeere"
        case .pompom: return "Pompon"
        case .dice: return "Stoffwürfel"
        case .chestnut: return "Kastanie"
        case .bag: return "Papiertüte"
        case .cushion: return "Kissen"
        case .tree: return "Katzenbaum"
        case .pumpkin: return "Kürbis"
        case .fir: return "Tannenbäumchen"
        case .sunbeam: return "Sonnenfleck"
        }
    }

    /// Name in der Sprache der App (`title` bleibt der interne, gespeicherte Name)
    static func displayTitle(_ k: Kind) -> String {
        switch k {
        case .bowl: return tr("Food bowl", "Futternapf")
        case .yarn: return tr("Ball of yarn", "Wollknäuel")
        case .gift: return tr("Gift", "Geschenk")
        case .mouse: return tr("Toy mouse", "Spielzeugmaus")
        case .box: return tr("Box", "Karton")
        case .ball: return tr("Bell ball", "Glöckchenball")
        case .paper: return tr("Paper ball", "Papierkugel")
        case .fish: return tr("Plush fish", "Stofffisch")
        case .spring: return tr("Spring", "Sprungfeder")
        case .feather: return tr("Feather", "Feder")
        case .cork: return tr("Wine cork", "Weinkorken")
        case .hairTie: return tr("Hair tie", "Haargummi")
        case .cap: return tr("Bottle cap", "Kronkorken")
        case .catnip: return tr("Catnip pillow", "Katzenminze-Kissen")
        case .pingpong: return tr("Ping-pong ball", "Pingpongball")
        case .strawberry: return tr("Plush strawberry", "Plüsch-Erdbeere")
        case .pompom: return tr("Pompom", "Pompon")
        case .dice: return tr("Fabric die", "Stoffwürfel")
        case .chestnut: return tr("Chestnut", "Kastanie")
        case .bag: return tr("Paper bag", "Papiertüte")
        case .cushion: return tr("Cushion", "Kissen")
        case .tree: return tr("Cat tree", "Kratzbaum")
        case .pumpkin: return tr("Pumpkin", "Kürbis")
        case .fir: return tr("Little Christmas tree", "Tannenbäumchen")
        case .sunbeam: return tr("Sunbeam", "Sonnenfleck")
        }
    }

    /// Stapelreihenfolge: Möbel unten, Spielzeug oben
    static func rank(_ k: Kind) -> Int {
        switch k {
        case .sunbeam: return -1     // ganz unten, ist ja nur Licht
        case .box, .bag, .cushion, .tree, .pumpkin, .fir: return 0
        case .bowl: return 1
        default: return 2
        }
    }

    static let toyKinds: [Kind] = [.yarn, .mouse, .ball, .paper, .fish, .spring,
                                   .feather, .cork, .hairTie, .cap, .catnip, .pingpong, .strawberry, .pompom, .dice, .chestnut]
    var isToy: Bool { Self.toyKinds.contains(kind) }

    /// Überraschungs-Möbel: tauchen ab und zu auf (immer nur eins) und verschwinden wieder
    static let furnitureKinds: [Kind] = [.box, .bag, .cushion, .tree, .pumpkin, .fir, .sunbeam]
    var isFurniture: Bool { Self.furnitureKinds.contains(kind) }
    /// Hineinsitzen bzw. -liegen (der Katzenbaum ist dagegen eine Fläche zum Hochspringen)
    static let nestKinds: [Kind] = [.box, .bag, .cushion, .pumpkin, .fir, .sunbeam]
    /// Mit Vorderwand, die über Büsi gezeichnet wird
    static let walledKinds: [Kind] = [.box, .bag, .pumpkin]

    /// Halbe Breite dessen, was man am Boden sieht (Katzeneinheiten)
    static func footprint(_ k: Kind) -> CGFloat {
        switch k {
        case .box: return 46
        case .bag: return 38
        case .cushion: return 50
        case .tree: return 50
        case .pumpkin: return 40
        case .fir: return 40
        case .sunbeam: return 55
        case .bowl: return 24
        default: return 16
        }
    }

    /// Katzenbaum: Höhe der Liegefläche und halbe Breite (Katzeneinheiten)
    static let treeTop: CGFloat = 116
    static let treeHalf: CGFloat = 48

    init(kind: Kind, x: CGFloat, y: CGFloat, amount: CGFloat) {
        self.kind = kind
        self.x = x
        self.y = y
        self.amount = amount
        let c = Self.canvas(kind)
        panel = CatPanel(size: NSSize(width: c.width * Settings.scale, height: c.height * Settings.scale))
        view = ItemView(frame: NSRect(origin: .zero, size: panel.frame.size))
        view.wantsLayer = true
        view.layerContentsRedrawPolicy = .onSetNeedsDisplay
        view.layer?.contentsFormat = .RGBA8Uint
        panel.contentView = view
        view.item = self
    }

    var isMoving: Bool { held || abs(vx) > 0.5 || abs(vy) > 0.5 || (!rollsFlag && angle != 0) }
    var rollsFlag: Bool { Self.phys(kind).rolls }
}

// MARK: - Darstellung der Gegenstände

enum ItemRenderer {
    static func draw(_ ctx: CGContext, item: DesktopItem) {
        switch item.kind {
        case .bowl: drawBowl(ctx, amount: item.amount)
        case .yarn: drawYarn(ctx, angle: item.angle, variant: Int(item.amount))
        case .ball: drawBall(ctx, angle: item.angle, variant: Int(item.amount))
        case .paper: drawPaper(ctx, angle: item.angle)
        case .fish: drawFish(ctx, angle: item.angle, variant: Int(item.amount))
        case .spring: drawSpring(ctx, squash: item.angle, variant: Int(item.amount))
        case .gift: drawGift(ctx, variant: Int(item.amount))
        case .mouse: drawToyMouse(ctx, angle: item.angle)
        case .box: drawBox(ctx, front: true, back: true)
        case .bag: drawBag(ctx, front: true, back: true)
        case .cushion: drawCushion(ctx, variant: Int(item.amount))
        case .tree: drawTree(ctx, variant: Int(item.amount))
        case .pumpkin: drawPumpkin(ctx, front: true, back: true)
        case .fir: drawFir(ctx)
        case .sunbeam: drawSunbeam(ctx)
        case .feather: drawFeather(ctx, angle: item.angle, variant: Int(item.amount))
        case .cork: drawCork(ctx, angle: item.angle)
        case .hairTie: drawHairTie(ctx, angle: item.angle, variant: Int(item.amount))
        case .cap: drawCap(ctx, angle: item.angle)
        case .catnip: drawCatnip(ctx, angle: item.angle)
        case .pingpong: drawPingpong(ctx, angle: item.angle, variant: Int(item.amount))
        case .strawberry: drawStrawberry(ctx, angle: item.angle)
        case .pompom: drawPompom(ctx, angle: item.angle, variant: Int(item.amount))
        case .dice: drawDice(ctx, angle: item.angle)
        case .chestnut: drawChestnut(ctx, angle: item.angle)
        }
    }

    static func drawToyMouse(_ ctx: CGContext, angle: CGFloat) {
        let line = CGColor(red: 0.30, green: 0.25, blue: 0.22, alpha: 1)
        ctx.setFillColor(Palette.shadow)
        ctx.fillEllipse(in: CGRect(x: -11, y: -2, width: 22, height: 4))
        ctx.saveGState()
        ctx.translateBy(x: 0, y: 5)
        ctx.rotate(by: sin(angle) * 0.15)
        ctx.setStrokeColor(CGColor(red: 0.85, green: 0.45, blue: 0.55, alpha: 1))
        ctx.setLineWidth(1.3)
        ctx.setLineCap(.round)
        let tail = CGMutablePath()
        tail.move(to: P(-8, -2)); tail.addCurve(to: P(-17, 1 + sin(angle * 2) * 2), control1: P(-11, -5), control2: P(-14, 3))
        ctx.addPath(tail); ctx.strokePath()
        let body = ellipseRect(P(0, 0), 19, 11)
        ctx.setFillColor(CGColor(red: 0.70, green: 0.71, blue: 0.76, alpha: 1))
        ctx.fillEllipse(in: body)
        ctx.setLineWidth(1.1)
        ctx.setStrokeColor(line); ctx.strokeEllipse(in: body)
        ctx.setFillColor(CGColor(red: 1, green: 0.7, blue: 0.75, alpha: 1))
        ctx.fillEllipse(in: ellipseRect(P(3, 5), 5.5, 5.5))
        ctx.strokeEllipse(in: ellipseRect(P(3, 5), 5.5, 5.5))
        ctx.setFillColor(line)
        ctx.fillEllipse(in: ellipseRect(P(6, 1), 1.7, 1.7))
        ctx.setFillColor(CGColor(red: 0.95, green: 0.45, blue: 0.55, alpha: 1))
        ctx.fillEllipse(in: ellipseRect(P(9.6, -0.6), 2.2, 2.2))
        ctx.restoreGState()
    }

    private static let cardboard = CGColor(red: 0.84, green: 0.66, blue: 0.44, alpha: 1)
    private static let cardboardDark = CGColor(red: 0.62, green: 0.46, blue: 0.29, alpha: 1)
    private static let cardboardLight = CGColor(red: 0.90, green: 0.75, blue: 0.54, alpha: 1)
    private static let cardboardLine = CGColor(red: 0.42, green: 0.29, blue: 0.17, alpha: 1)

    /// Kartonschachtel; die Vorderseite wird auch über Büsi gezeichnet, wenn sie drinsitzt.
    static func drawBox(_ ctx: CGContext, front: Bool, back: Bool) {
        ctx.setLineJoin(.round)
        ctx.setLineWidth(1.4)
        ctx.setStrokeColor(cardboardLine)
        if back {
            ctx.setFillColor(Palette.shadow)
            ctx.fillEllipse(in: CGRect(x: -52, y: -4, width: 104, height: 8))
            // hintere Klappe & Innenraum
            let flap = CGMutablePath()
            flap.move(to: P(-38, 34)); flap.addLine(to: P(38, 34)); flap.addLine(to: P(34, 48)); flap.addLine(to: P(-35, 47)); flap.closeSubpath()
            ctx.addPath(flap); ctx.setFillColor(cardboardLight); ctx.drawPath(using: .fillStroke)
            let inside = CGRect(x: -41, y: 8, width: 82, height: 28)
            ctx.setFillColor(cardboardDark); ctx.fill(inside); ctx.stroke(inside)
        }
        if front {
            let face = CGRect(x: -44, y: 0, width: 88, height: 30)
            ctx.setFillColor(cardboard); ctx.fill(face); ctx.stroke(face)
            // Klebeband & „Fragile“-Pfötchen
            ctx.setFillColor(CGColor(red: 0.93, green: 0.84, blue: 0.62, alpha: 0.9))
            ctx.fill(CGRect(x: -6, y: 18, width: 12, height: 12))
            ctx.setFillColor(cardboardDark.copy(alpha: 0.55)!)
            ctx.fillEllipse(in: ellipseRect(P(-26, 12), 6, 5))
            for (dx, dy) in [(-29.5, 16.5), (-27, 18), (-24.5, 18), (-22, 16.5)] as [(CGFloat, CGFloat)] {
                ctx.fillEllipse(in: ellipseRect(P(dx + 0.5, dy), 2.2, 2.2))
            }
            // seitliche Klappen
            ctx.setStrokeColor(cardboardLine)
            for sx in [CGFloat(-1), 1] {
                let f = CGMutablePath()
                f.move(to: P(sx * 44, 30)); f.addLine(to: P(sx * 58, 39)); f.addLine(to: P(sx * 54, 45)); f.addLine(to: P(sx * 41, 34)); f.closeSubpath()
                ctx.addPath(f); ctx.setFillColor(cardboardLight); ctx.drawPath(using: .fillStroke)
            }
        }
    }

    private static let kraft = CGColor(red: 0.80, green: 0.63, blue: 0.43, alpha: 1)
    private static let kraftLight = CGColor(red: 0.87, green: 0.72, blue: 0.53, alpha: 1)
    private static let kraftDark = CGColor(red: 0.55, green: 0.40, blue: 0.26, alpha: 1)

    /// Papiertüte, oben offen; die Vorderseite wird über Büsi gezeichnet, wenn sie drinsitzt.
    static func drawBag(_ ctx: CGContext, front: Bool, back: Bool) {
        ctx.setLineJoin(.round)
        ctx.setLineCap(.round)
        ctx.setLineWidth(1.3)
        ctx.setStrokeColor(cardboardLine)
        ctx.saveGState()
        ctx.scaleBy(x: 1.2, y: 1)      // breit genug für eine sitzende Katze
        defer { ctx.restoreGState() }
        if back {
            ctx.setFillColor(Palette.shadow)
            ctx.fillEllipse(in: CGRect(x: -38, y: -3, width: 76, height: 6))
            // Hinterwand ragt etwas höher, innen dunkel
            let rim = CGMutablePath()
            rim.move(to: P(-30, 36)); rim.addLine(to: P(-29, 47)); rim.addLine(to: P(-20, 45)); rim.addLine(to: P(-9, 48))
            rim.addLine(to: P(3, 45)); rim.addLine(to: P(15, 48)); rim.addLine(to: P(29, 45)); rim.addLine(to: P(30, 36)); rim.closeSubpath()
            ctx.addPath(rim); ctx.setFillColor(kraftLight); ctx.drawPath(using: .fillStroke)
            let inside = CGRect(x: -29, y: 6, width: 58, height: 32)
            ctx.setFillColor(kraftDark); ctx.fill(inside)
        }
        if front {
            // leicht zerknitterte Vorderseite mit umgeschlagenem Rand
            let face = CGMutablePath()
            face.move(to: P(-32, 0)); face.addLine(to: P(32, 0)); face.addLine(to: P(31, 36))
            face.addLine(to: P(20, 34.5)); face.addLine(to: P(8, 37)); face.addLine(to: P(-6, 34.5)); face.addLine(to: P(-19, 36.5))
            face.addLine(to: P(-31, 35)); face.closeSubpath()
            ctx.addPath(face); ctx.setFillColor(kraft); ctx.drawPath(using: .fillStroke)
            ctx.saveGState(); ctx.addPath(face); ctx.clip()
            ctx.setFillColor(kraftLight)
            ctx.fill(CGRect(x: -33, y: 28, width: 66, height: 10))
            ctx.setStrokeColor(kraftDark.copy(alpha: 0.6)!); ctx.setLineWidth(1)
            ctx.strokeLineSegments(between: [P(-33, 28), P(33, 28.5)])
            // Falten
            ctx.setStrokeColor(kraftDark.copy(alpha: 0.35)!)
            ctx.strokeLineSegments(between: [P(-14, 2), P(-12, 26), P(11, 3), P(13, 25), P(-2, 8), P(1, 20)])
            ctx.restoreGState()
            // Herzchen-Aufdruck
            ctx.setFillColor(CGColor(red: 0.85, green: 0.35, blue: 0.32, alpha: 0.75))
            let h = CGMutablePath()
            h.move(to: P(0, 10)); h.addCurve(to: P(0, 19), control1: P(-9, 15), control2: P(-4, 22))
            h.addCurve(to: P(0, 10), control1: P(4, 22), control2: P(9, 15))
            ctx.addPath(h); ctx.fillPath()
        }
    }

    private static func cushionColors(_ v: Int) -> (CGColor, CGColor, CGColor) {
        switch v % 3 {
        case 0: return (CGColor(red: 0.55, green: 0.70, blue: 0.82, alpha: 1), CGColor(red: 0.70, green: 0.82, blue: 0.91, alpha: 1), CGColor(red: 0.30, green: 0.42, blue: 0.54, alpha: 1))
        case 1: return (CGColor(red: 0.88, green: 0.62, blue: 0.64, alpha: 1), CGColor(red: 0.95, green: 0.76, blue: 0.77, alpha: 1), CGColor(red: 0.58, green: 0.33, blue: 0.36, alpha: 1))
        default: return (CGColor(red: 0.66, green: 0.74, blue: 0.52, alpha: 1), CGColor(red: 0.79, green: 0.85, blue: 0.66, alpha: 1), CGColor(red: 0.38, green: 0.45, blue: 0.27, alpha: 1))
        }
    }

    /// Rundes Bodenkissen mit Knöpfen
    static func drawCushion(_ ctx: CGContext, variant: Int) {
        let (base, light, line) = cushionColors(variant)
        ctx.setFillColor(Palette.shadow)
        ctx.fillEllipse(in: CGRect(x: -52, y: -3, width: 104, height: 6))
        let body = CGPath(roundedRect: CGRect(x: -50, y: 0, width: 100, height: 15), cornerWidth: 7.5, cornerHeight: 7.5, transform: nil)
        ctx.addPath(body); ctx.setFillColor(base); ctx.setStrokeColor(line); ctx.setLineWidth(1.3); ctx.drawPath(using: .fillStroke)
        ctx.setFillColor(light)
        ctx.fillEllipse(in: CGRect(x: -42, y: 8, width: 84, height: 6))
        ctx.setFillColor(line.copy(alpha: 0.7)!)
        for x in [CGFloat(-26), 0, 26] { ctx.fillEllipse(in: ellipseRect(P(x, 8), 3, 2.4)) }
        // Quasten an den Ecken
        ctx.setStrokeColor(line); ctx.setLineWidth(1.2); ctx.setLineCap(.round)
        for sx in [CGFloat(-1), 1] {
            ctx.strokeLineSegments(between: [P(sx * 49, 9), P(sx * 54, 11), P(sx * 49, 9), P(sx * 54, 6)])
        }
    }

    private static let plush = CGColor(red: 0.78, green: 0.74, blue: 0.70, alpha: 1)
    private static let plushLight = CGColor(red: 0.87, green: 0.84, blue: 0.80, alpha: 1)
    private static let plushLine = CGColor(red: 0.45, green: 0.41, blue: 0.38, alpha: 1)
    private static let sisal = CGColor(red: 0.86, green: 0.76, blue: 0.56, alpha: 1)
    private static let sisalLine = CGColor(red: 0.62, green: 0.52, blue: 0.34, alpha: 1)

    /// Katzenbaum: Sockel, Sisalstamm, Liegebrett oben (Höhe `DesktopItem.treeTop`) und ein Pompon an der Schnur
    static func drawTree(_ ctx: CGContext, variant: Int) {
        let top = DesktopItem.treeTop, half = DesktopItem.treeHalf
        ctx.setLineJoin(.round)
        ctx.setLineCap(.round)
        ctx.setFillColor(Palette.shadow)
        ctx.fillEllipse(in: CGRect(x: -56, y: -3, width: 112, height: 6))
        // Stamm mit Sisal
        let post = CGRect(x: -8, y: 8, width: 16, height: top - 18)
        ctx.setFillColor(sisal); ctx.fill(post)
        ctx.setStrokeColor(sisalLine); ctx.setLineWidth(0.9)
        var y = post.minY + 2.5
        while y < post.maxY - 1 {
            ctx.strokeLineSegments(between: [P(post.minX, y), P(post.maxX, y + 1.2)])
            y += 3.4
        }
        ctx.setLineWidth(1.3); ctx.stroke(post)
        // Sockel
        let base = CGPath(roundedRect: CGRect(x: -50, y: 0, width: 100, height: 10), cornerWidth: 4, cornerHeight: 4, transform: nil)
        ctx.addPath(base); ctx.setFillColor(plush); ctx.setStrokeColor(plushLine); ctx.drawPath(using: .fillStroke)
        ctx.setFillColor(plushLight); ctx.fill(CGRect(x: -46, y: 6.5, width: 92, height: 2))
        // Liegebrett mit Polster
        let shelf = CGPath(roundedRect: CGRect(x: -half, y: top - 12, width: 2 * half, height: 12), cornerWidth: 5, cornerHeight: 5, transform: nil)
        ctx.addPath(shelf); ctx.setFillColor(plush); ctx.setStrokeColor(plushLine); ctx.drawPath(using: .fillStroke)
        ctx.setFillColor(plushLight); ctx.fill(CGRect(x: -half + 5, y: top - 4.5, width: 2 * half - 10, height: 2.5))
        // Pompon an der Schnur
        let (c, l, line) = cushionColors(variant + 1)
        let px = half - 9, py = top - 40
        ctx.setStrokeColor(plushLine); ctx.setLineWidth(0.9)
        ctx.strokeLineSegments(between: [P(px, top - 12), P(px, py + 5)])
        ctx.setFillColor(c); ctx.setStrokeColor(line); ctx.setLineWidth(1.1)
        ctx.addEllipse(in: ellipseRect(P(px, py), 10, 10)); ctx.drawPath(using: .fillStroke)
        ctx.setFillColor(l); ctx.fillEllipse(in: ellipseRect(P(px - 1.5, py + 1.5), 4, 4))
    }

    private static let pumpkinOrange = CGColor(red: 0.96, green: 0.55, blue: 0.16, alpha: 1)
    private static let pumpkinDark = CGColor(red: 0.62, green: 0.30, blue: 0.08, alpha: 1)

    /// Ausgehöhlter Kürbis mit Gesicht; die Vorderseite wird über Büsi gezeichnet, wenn sie drinsitzt.
    static func drawPumpkin(_ ctx: CGContext, front: Bool, back: Bool) {
        ctx.setLineJoin(.round)
        ctx.setLineCap(.round)
        ctx.setLineWidth(1.4)
        if back {
            ctx.setFillColor(Palette.shadow)
            ctx.fillEllipse(in: CGRect(x: -44, y: -3, width: 88, height: 6))
            // hinterer Rand mit Stiel, innen dunkel
            let rim = ellipseRect(P(0, 33), 74, 16)
            ctx.setFillColor(pumpkinOrange); ctx.setStrokeColor(pumpkinDark)
            ctx.addEllipse(in: rim); ctx.drawPath(using: .fillStroke)
            ctx.setFillColor(CGColor(red: 0.45, green: 0.20, blue: 0.06, alpha: 1))
            ctx.fillEllipse(in: ellipseRect(P(0, 32), 64, 11))
            let stem = CGMutablePath()
            stem.move(to: P(6, 39)); stem.addQuadCurve(to: P(12, 50), control: P(7, 47)); stem.addLine(to: P(15, 48)); stem.addQuadCurve(to: P(11, 39), control: P(11, 44))
            ctx.addPath(stem); ctx.setFillColor(CGColor(red: 0.40, green: 0.52, blue: 0.22, alpha: 1)); ctx.drawPath(using: .fillStroke)
        }
        if front {
            let body = CGMutablePath()
            body.move(to: P(-37, 31))
            body.addCurve(to: P(-14, 0), control1: P(-46, 16), control2: P(-32, 0))
            body.addLine(to: P(14, 0))
            body.addCurve(to: P(37, 31), control1: P(32, 0), control2: P(46, 16))
            body.addQuadCurve(to: P(-37, 31), control: P(0, 31))
            ctx.addPath(body); ctx.setFillColor(pumpkinOrange); ctx.setStrokeColor(pumpkinDark); ctx.drawPath(using: .fillStroke)
            // Rippen
            ctx.saveGState(); ctx.addPath(body); ctx.clip()
            ctx.setStrokeColor(pumpkinDark.copy(alpha: 0.45)!); ctx.setLineWidth(1.1)
            for x in [CGFloat(-22), 22] {
                let r = CGMutablePath(); r.move(to: P(x, 28)); r.addQuadCurve(to: P(x * 0.6, 0), control: P(x * 1.25, 12))
                ctx.addPath(r); ctx.strokePath()
            }
            ctx.restoreGState()
            // Gesicht mit warmem Schein
            let glow = CGColor(red: 1.0, green: 0.86, blue: 0.35, alpha: 1)
            ctx.setFillColor(glow)
            for sx in [CGFloat(-1), 1] {
                let eye = CGMutablePath()
                eye.move(to: P(sx * 13, 19)); eye.addLine(to: P(sx * 18, 12)); eye.addLine(to: P(sx * 8, 12)); eye.closeSubpath()
                ctx.addPath(eye); ctx.fillPath()
            }
            let mouth = CGMutablePath()
            mouth.move(to: P(-14, 8)); mouth.addLine(to: P(-8, 4)); mouth.addLine(to: P(-4, 7)); mouth.addLine(to: P(0, 3))
            mouth.addLine(to: P(4, 7)); mouth.addLine(to: P(8, 4)); mouth.addLine(to: P(14, 8)); mouth.addQuadCurve(to: P(-14, 8), control: P(0, -3))
            ctx.addPath(mouth); ctx.fillPath()
        }
    }

    /// Tannenbäumli mit Kugeln, Stern und zwei Päckli – Büsi schläft davor
    static func drawFir(_ ctx: CGContext) {
        ctx.setLineJoin(.round)
        ctx.setFillColor(Palette.shadow)
        ctx.fillEllipse(in: CGRect(x: -46, y: -3, width: 92, height: 6))
        ctx.setFillColor(CGColor(red: 0.45, green: 0.30, blue: 0.18, alpha: 1))
        ctx.fill(CGRect(x: -5, y: 0, width: 10, height: 14))
        let green = CGColor(red: 0.26, green: 0.56, blue: 0.34, alpha: 1)
        let dark = CGColor(red: 0.13, green: 0.34, blue: 0.20, alpha: 1)
        for (y, w, h) in [(CGFloat(12), CGFloat(76), CGFloat(40)), (40, 60, 36), (66, 42, 34)] {
            let tri = CGMutablePath()
            tri.move(to: P(-w / 2, y)); tri.addQuadCurve(to: P(w / 2, y), control: P(0, y - 6)); tri.addLine(to: P(0, y + h)); tri.closeSubpath()
            ctx.addPath(tri); ctx.setFillColor(green); ctx.setStrokeColor(dark); ctx.setLineWidth(1.3); ctx.drawPath(using: .fillStroke)
        }
        let balls: [(CGPoint, Int)] = [(P(-20, 20), 0), (P(14, 24), 3), (P(-6, 33), 1), (P(18, 46), 0), (P(-14, 50), 3), (P(4, 60), 1), (P(-6, 76), 0), (P(8, 82), 3)]
        for (p, c) in balls {
            let (col, light, line) = toyColors(c)
            ctx.setFillColor(col); ctx.setStrokeColor(line); ctx.setLineWidth(0.8)
            ctx.addEllipse(in: ellipseRect(p, 6, 6)); ctx.drawPath(using: .fillStroke)
            ctx.setFillColor(light); ctx.fillEllipse(in: ellipseRect(P(p.x - 1, p.y + 1), 2, 2))
        }
        // Stern
        let star = CGMutablePath()
        for k in 0..<10 {
            let a = CGFloat(k) * .pi / 5 + .pi / 2, r: CGFloat = k % 2 == 0 ? 7 : 3
            let pt = P(cos(a) * r, 104 + sin(a) * r)
            if k == 0 { star.move(to: pt) } else { star.addLine(to: pt) }
        }
        star.closeSubpath()
        ctx.addPath(star); ctx.setFillColor(CGColor(red: 1, green: 0.84, blue: 0.30, alpha: 1))
        ctx.setStrokeColor(CGColor(red: 0.70, green: 0.50, blue: 0.10, alpha: 1)); ctx.setLineWidth(1); ctx.drawPath(using: .fillStroke)
        // Päckli
        for (x, w, h, c) in [(CGFloat(-36), CGFloat(14), CGFloat(11), 0), (26, 16, 9, 1)] {
            let (col, _, line) = toyColors(c)
            let r = CGRect(x: x, y: 0, width: w, height: h)
            ctx.setFillColor(col); ctx.setStrokeColor(line); ctx.setLineWidth(1); ctx.addRect(r); ctx.drawPath(using: .fillStroke)
            ctx.setFillColor(CGColor(red: 1, green: 0.92, blue: 0.55, alpha: 1))
            ctx.fill(CGRect(x: r.midX - 1.2, y: 0, width: 2.4, height: h))
        }
    }

    /// Warmer Sonnenfleck am Boden, mit schwachen Strahlen schräg von oben
    static func drawSunbeam(_ ctx: CGContext) {
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        // Strahlen
        ctx.saveGState()
        let rays = CGMutablePath()
        rays.move(to: P(-58, 2)); rays.addLine(to: P(58, 2)); rays.addLine(to: P(8, 74)); rays.addLine(to: P(-70, 74)); rays.closeSubpath()
        ctx.addPath(rays); ctx.clip()
        let rg = CGGradient(colorsSpace: space, colors: [CGColor(red: 1, green: 0.88, blue: 0.45, alpha: 0.34), CGColor(red: 1, green: 0.88, blue: 0.45, alpha: 0)] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(rg, start: P(0, 2), end: P(-30, 74), options: [])
        ctx.restoreGState()
        // Fleck
        ctx.saveGState()
        ctx.translateBy(x: 0, y: 2)
        ctx.scaleBy(x: 1, y: 0.16)
        let g = CGGradient(colorsSpace: space, colors: [CGColor(red: 1, green: 0.84, blue: 0.36, alpha: 0.85), CGColor(red: 1, green: 0.86, blue: 0.40, alpha: 0)] as CFArray, locations: [0, 1])!
        ctx.drawRadialGradient(g, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 66, options: [])
        ctx.restoreGState()
    }

    /// Roter Laserpunkt mit Schein.
    /// Schnur vom Mauszeiger mit einer bunten Feder daran
    static func drawWand(_ ctx: CGContext, top: CGPoint, sway: CGFloat) {
        let tip = P(top.x + sway * 30, top.y - 44)
        let string = CGMutablePath()
        string.move(to: top)
        string.addQuadCurve(to: tip, control: P(top.x + sway * 8, top.y - 26))
        ctx.addPath(string)
        ctx.setStrokeColor(CGColor(red: 0.45, green: 0.40, blue: 0.36, alpha: 0.9))
        ctx.setLineWidth(1.1)
        ctx.strokePath()
        ctx.saveGState()
        ctx.translateBy(x: tip.x, y: tip.y)
        ctx.rotate(by: sway * 0.6)
        for (k, (dx, w, h)) in [(CGFloat(-4), CGFloat(7), CGFloat(24)), (4, 7, 22), (0, 8, 28)].enumerated() {
            let (c, l, _) = toyColors([4, 1, 0][k])
            let r = ellipseRect(P(dx * 0.6, -h / 2 + 1), w, h)
            ctx.saveGState()
            ctx.translateBy(x: r.midX, y: r.maxY); ctx.rotate(by: dx * 0.06); ctx.translateBy(x: -r.midX, y: -r.maxY)
            ctx.setFillColor(c); ctx.fillEllipse(in: r)
            ctx.setStrokeColor(l); ctx.setLineWidth(1)
            ctx.strokeLineSegments(between: [P(r.midX, r.maxY), P(r.midX, r.minY + 2)])
            ctx.restoreGState()
        }
        ctx.setFillColor(CGColor(red: 0.98, green: 0.80, blue: 0.35, alpha: 1))
        ctx.fillEllipse(in: ellipseRect(P(0, 1), 4, 4))
        ctx.restoreGState()
    }

    static func drawLaser(_ ctx: CGContext, at c: CGPoint, pulse: CGFloat) {
        for (r, a) in [(9.0, 0.10), (6.0, 0.22), (4.0, 0.5)] as [(CGFloat, CGFloat)] {
            ctx.setFillColor(CGColor(red: 1, green: 0.1, blue: 0.12, alpha: a * (0.85 + 0.15 * pulse)))
            ctx.fillEllipse(in: ellipseRect(c, r * 2, r * 2))
        }
        ctx.setFillColor(CGColor(red: 1, green: 0.55, blue: 0.55, alpha: 1))
        ctx.fillEllipse(in: ellipseRect(c, 3.4, 3.4))
    }

    static func drawBowl(_ ctx: CGContext, amount: CGFloat) {
        let rimColor = CGColor(red: 0.62, green: 0.80, blue: 0.97, alpha: 1)
        let bowlColor = CGColor(red: 0.47, green: 0.68, blue: 0.92, alpha: 1)
        let line = CGColor(red: 0.20, green: 0.34, blue: 0.55, alpha: 1)

        ctx.setFillColor(Palette.shadow)
        ctx.fillEllipse(in: CGRect(x: -24, y: -3, width: 48, height: 6))

        // Napfkörper
        let body = CGMutablePath()
        body.move(to: P(-23, 14))
        body.addLine(to: P(23, 14))
        body.addCurve(to: P(16, 0), control1: P(22, 7), control2: P(20, 1))
        body.addLine(to: P(-16, 0))
        body.addCurve(to: P(-23, 14), control1: P(-20, 1), control2: P(-22, 7))
        body.closeSubpath()
        ctx.addPath(body)
        ctx.setFillColor(bowlColor)
        ctx.setStrokeColor(line)
        ctx.setLineWidth(1.5)
        ctx.setLineJoin(.round)
        ctx.drawPath(using: .fillStroke)

        // kleiner Pfotenabdruck vorne
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.85))
        ctx.fillEllipse(in: CGRect(x: -2.6, y: 3.6, width: 5.2, height: 4.2))
        for (dx, dy) in [(-3.6, 8.2), (-1.2, 9.4), (1.2, 9.4), (3.6, 8.2)] as [(CGFloat, CGFloat)] {
            ctx.fillEllipse(in: CGRect(x: dx - 0.9, y: dy - 0.9, width: 1.8, height: 1.8))
        }

        // Rand
        let rim = CGRect(x: -24, y: 10.5, width: 48, height: 8)
        ctx.setFillColor(rimColor)
        ctx.fillEllipse(in: rim)
        ctx.setStrokeColor(line)
        ctx.strokeEllipse(in: rim)

        // Futter
        if amount > 0.5 {
            let inner = CGRect(x: -20, y: 11.8, width: 40, height: 5.6)
            ctx.saveGState()
            let mound = CGMutablePath()
            let hgt = 1 + 6 * clamp(amount / 100, 0, 1)
            mound.addEllipse(in: CGRect(x: inner.minX, y: inner.minY, width: inner.width, height: inner.height))
            mound.addEllipse(in: CGRect(x: -15 * sqrt(amount / 100), y: 13 - hgt / 2 + 1.5, width: 30 * sqrt(amount / 100), height: hgt + 2))
            ctx.addPath(mound)
            ctx.clip()
            ctx.setFillColor(CGColor(red: 0.66, green: 0.42, blue: 0.22, alpha: 1))
            ctx.fill(CGRect(x: -22, y: 10, width: 44, height: 14))
            ctx.setFillColor(CGColor(red: 0.50, green: 0.30, blue: 0.15, alpha: 1))
            var seed: UInt32 = 7
            for _ in 0..<26 {
                seed = seed &* 1103515245 &+ 12345
                let kx = CGFloat(Int(seed >> 16) % 40) - 20
                seed = seed &* 1103515245 &+ 12345
                let ky = 11 + CGFloat(Int(seed >> 16) % 11)
                ctx.fillEllipse(in: CGRect(x: kx - 1.4, y: ky - 1.1, width: 2.8, height: 2.2))
            }
            ctx.restoreGState()
        } else {
            ctx.setFillColor(CGColor(red: 0.42, green: 0.60, blue: 0.85, alpha: 1))
            ctx.fillEllipse(in: CGRect(x: -20, y: 11.8, width: 40, height: 5.6))
        }
    }
    static func drawGift(_ ctx: CGContext, variant: Int) {
        let line = CGColor(red: 0.30, green: 0.25, blue: 0.22, alpha: 1)
        ctx.setFillColor(Palette.shadow)
        ctx.fillEllipse(in: CGRect(x: -11, y: -2, width: 22, height: 4))
        switch variant % 4 {
        case 0:
            // Spielzeugmaus
            ctx.setStrokeColor(CGColor(red: 0.85, green: 0.45, blue: 0.55, alpha: 1))
            ctx.setLineWidth(1.2)
            let tail = CGMutablePath()
            tail.move(to: P(-8, 3)); tail.addCurve(to: P(-16, 5), control1: P(-11, 0), control2: P(-13, 7))
            ctx.addPath(tail); ctx.strokePath()
            let body = ellipseRect(P(0, 5), 18, 10)
            ctx.setFillColor(CGColor(red: 0.72, green: 0.72, blue: 0.76, alpha: 1))
            ctx.fillEllipse(in: body)
            ctx.setStrokeColor(line); ctx.strokeEllipse(in: body)
            ctx.setFillColor(CGColor(red: 1, green: 0.7, blue: 0.75, alpha: 1))
            ctx.fillEllipse(in: ellipseRect(P(3, 10), 5, 5))
            ctx.strokeEllipse(in: ellipseRect(P(3, 10), 5, 5))
            ctx.setFillColor(line)
            ctx.fillEllipse(in: ellipseRect(P(6, 6), 1.6, 1.6))
            ctx.fillEllipse(in: ellipseRect(P(9.2, 4.6), 1.8, 1.8))
        case 1:
            // Blume
            ctx.setStrokeColor(CGColor(red: 0.35, green: 0.6, blue: 0.3, alpha: 1))
            ctx.setLineWidth(1.6)
            ctx.strokeLineSegments(between: [P(-6, 2), P(8, 6)])
            ctx.setFillColor(CGColor(red: 0.45, green: 0.72, blue: 0.38, alpha: 1))
            ctx.fillEllipse(in: ellipseRect(P(0, 2), 6, 3))
            for k in 0..<5 {
                let a = CGFloat(k) / 5 * 2 * .pi
                ctx.setFillColor(CGColor(red: 1, green: 0.62, blue: 0.75, alpha: 1))
                ctx.fillEllipse(in: ellipseRect(P(10 + cos(a) * 3.2, 7 + sin(a) * 3.2), 4.4, 4.4))
            }
            ctx.setFillColor(CGColor(red: 1, green: 0.85, blue: 0.35, alpha: 1))
            ctx.fillEllipse(in: ellipseRect(P(10, 7), 3.2, 3.2))
        case 3:
            // bemaltes Osterei
            let egg = ellipseRect(P(0, 7.5), 13, 16)
            ctx.saveGState(); ctx.translateBy(x: 0, y: 7.5); ctx.rotate(by: -0.2); ctx.translateBy(x: 0, y: -7.5)
            ctx.setFillColor(CGColor(red: 0.55, green: 0.78, blue: 0.98, alpha: 1)); ctx.fillEllipse(in: egg)
            ctx.saveGState(); ctx.addEllipse(in: egg); ctx.clip()
            ctx.setStrokeColor(CGColor(red: 1, green: 0.85, blue: 0.35, alpha: 1)); ctx.setLineWidth(2.2)
            ctx.strokeLineSegments(between: [P(-8, 6), P(8, 9)])
            ctx.setFillColor(CGColor(red: 0.98, green: 0.45, blue: 0.58, alpha: 1))
            for p in [P(-3, 12), P(3, 2.5), P(-1, 3)] { ctx.fillEllipse(in: ellipseRect(p, 2.6, 2.6)) }
            ctx.restoreGState()
            ctx.setStrokeColor(line); ctx.setLineWidth(1.1); ctx.strokeEllipse(in: egg)
            ctx.restoreGState()
        default:
            // Herbstblatt
            let leaf = CGMutablePath()
            leaf.move(to: P(-9, 3))
            leaf.addQuadCurve(to: P(9, 4), control: P(0, 13))
            leaf.addQuadCurve(to: P(-9, 3), control: P(0, -4))
            ctx.addPath(leaf)
            ctx.setFillColor(CGColor(red: 0.92, green: 0.55, blue: 0.22, alpha: 1))
            ctx.setStrokeColor(CGColor(red: 0.6, green: 0.3, blue: 0.12, alpha: 1))
            ctx.setLineWidth(1.1)
            ctx.drawPath(using: .fillStroke)
            ctx.strokeLineSegments(between: [P(-11, 2.5), P(8, 4)])
        }
    }

    /// Fröhliche Spielzeugfarben: (Grundton, hell, Linie)
    static func toyColors(_ v: Int) -> (CGColor, CGColor, CGColor) {
        let all: [(CGFloat, CGFloat, CGFloat)] = [
            (0.93, 0.43, 0.53), (0.40, 0.62, 0.95), (0.45, 0.78, 0.50), (0.98, 0.76, 0.30), (0.70, 0.52, 0.92), (0.98, 0.55, 0.30),
        ]
        let c = all[((v % all.count) + all.count) % all.count]
        return (CGColor(red: c.0, green: c.1, blue: c.2, alpha: 1),
                CGColor(red: min(1, c.0 + 0.2), green: min(1, c.1 + 0.2), blue: min(1, c.2 + 0.2), alpha: 1),
                CGColor(red: c.0 * 0.6, green: c.1 * 0.55, blue: c.2 * 0.6, alpha: 1))
    }

    static func drawBall(_ ctx: CGContext, angle: CGFloat, variant: Int) {
        let r: CGFloat = 10
        let (base, light, line) = toyColors(variant)
        ctx.setFillColor(Palette.shadow)
        ctx.fillEllipse(in: CGRect(x: -r, y: -2.5, width: 2 * r, height: 5))
        ctx.saveGState()
        ctx.translateBy(x: 0, y: r)
        ctx.rotate(by: angle)
        let ball = CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r)
        ctx.setFillColor(base)
        ctx.fillEllipse(in: ball)
        ctx.saveGState()
        ctx.addEllipse(in: ball); ctx.clip()
        ctx.setFillColor(light)
        ctx.fill(CGRect(x: -r, y: -2.6, width: 2 * r, height: 5.2))       // Streifen
        ctx.setFillColor(CGColor(red: 1, green: 0.85, blue: 0.3, alpha: 1))
        ctx.fillEllipse(in: ellipseRect(P(0, 0), 4.4, 4.4))               // Glöckchen
        ctx.setFillColor(CGColor(red: 0.55, green: 0.40, blue: 0.10, alpha: 1))
        ctx.fillEllipse(in: ellipseRect(P(0, -0.6), 1.4, 1.4))
        ctx.restoreGState()
        ctx.setStrokeColor(line)
        ctx.setLineWidth(1.4)
        ctx.strokeEllipse(in: ball)
        ctx.restoreGState()
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.7))
        ctx.fillEllipse(in: ellipseRect(P(-3.5, r + 4), 4, 3))             // Glanz
    }

    static func drawPaper(_ ctx: CGContext, angle: CGFloat) {
        let r: CGFloat = 9.5
        ctx.setFillColor(Palette.shadow)
        ctx.fillEllipse(in: CGRect(x: -r, y: -2.5, width: 2 * r, height: 5))
        ctx.saveGState()
        ctx.translateBy(x: 0, y: r)
        ctx.rotate(by: angle)
        let jag: [CGFloat] = [1, 0.8, 1.05, 0.85, 1.1, 0.9, 1, 0.78, 1.08, 0.88, 1.02]
        let path = CGMutablePath()
        for (k, f) in jag.enumerated() {
            let a = CGFloat(k) / CGFloat(jag.count) * 2 * .pi
            let p = P(cos(a) * r * f, sin(a) * r * f)
            if k == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.closeSubpath()
        ctx.addPath(path)
        ctx.setFillColor(CGColor(red: 0.98, green: 0.97, blue: 0.93, alpha: 1))
        ctx.setStrokeColor(CGColor(red: 0.55, green: 0.55, blue: 0.58, alpha: 1))
        ctx.setLineWidth(1.2)
        ctx.setLineJoin(.round)
        ctx.drawPath(using: .fillStroke)
        ctx.setStrokeColor(CGColor(red: 0.70, green: 0.70, blue: 0.74, alpha: 1))
        ctx.setLineWidth(0.9)
        ctx.strokeLineSegments(between: [P(-5, 3), P(1, -1), P(1, -1), P(4, 4), P(-2, -6), P(3, -3), P(-6, -2), P(-3, -5)])
        ctx.restoreGState()
    }

    static func drawFish(_ ctx: CGContext, angle: CGFloat, variant: Int) {
        let (base, light, line) = toyColors(variant + 1)
        ctx.setFillColor(Palette.shadow)
        ctx.fillEllipse(in: CGRect(x: -16, y: -2, width: 32, height: 4))
        ctx.saveGState()
        ctx.translateBy(x: 0, y: 7)
        ctx.rotate(by: angle)
        let tail = CGMutablePath()
        tail.move(to: P(-11, 0))
        tail.addLine(to: P(-21, 6.5))
        tail.addQuadCurve(to: P(-21, -6.5), control: P(-17, 0))
        tail.closeSubpath()
        ctx.addPath(tail)
        ctx.setFillColor(light); ctx.setStrokeColor(line); ctx.setLineWidth(1.2); ctx.setLineJoin(.round)
        ctx.drawPath(using: .fillStroke)
        let body = ellipseRect(P(1, 0), 27, 13)
        ctx.setFillColor(base)
        ctx.fillEllipse(in: body)
        ctx.saveGState()
        ctx.addEllipse(in: body); ctx.clip()
        ctx.setStrokeColor(light); ctx.setLineWidth(2.2)
        ctx.strokeLineSegments(between: [P(-3, -8), P(-5, 8), P(3, -8), P(1, 8)])
        ctx.restoreGState()
        ctx.setStrokeColor(line); ctx.setLineWidth(1.2)
        ctx.strokeEllipse(in: body)
        ctx.setFillColor(Palette.eye)
        ctx.fillEllipse(in: ellipseRect(P(8.5, 1.5), 2.6, 2.6))
        ctx.setFillColor(Palette.white)
        ctx.fillEllipse(in: ellipseRect(P(9, 2.1), 0.9, 0.9))
        ctx.restoreGState()
    }

    /// Bunte Spirale; squash < 0 = zusammengedrückt, > 0 = gestreckt
    static func drawSpring(_ ctx: CGContext, squash: CGFloat, variant: Int) {
        ctx.setFillColor(Palette.shadow)
        ctx.fillEllipse(in: CGRect(x: -10, y: -2.5, width: 20, height: 5))
        let h = 3.2 * (1 + clamp(squash, -0.45, 0.6))
        for k in 0..<6 {
            let (c, _, line) = toyColors(variant + k)
            let r = ellipseRect(P(0, 3 + CGFloat(k) * h), 18, 6)
            ctx.setStrokeColor(line); ctx.setLineWidth(3.6); ctx.strokeEllipse(in: r)
            ctx.setStrokeColor(c); ctx.setLineWidth(2.2); ctx.strokeEllipse(in: r)
        }
    }

    static func drawYarn(_ ctx: CGContext, angle: CGFloat, variant: Int = 0) {
        let r = DesktopItem.yarnRadius
        let (yarn, light, line) = toyColors(variant)

        ctx.setFillColor(Palette.shadow)
        ctx.fillEllipse(in: CGRect(x: -r, y: -2.5, width: 2 * r, height: 5))

        // loser Faden
        let thread = CGMutablePath()
        thread.move(to: P(r * 0.55, 2.5))
        thread.addCurve(to: P(r + 10, 0.8), control1: P(r + 1, -1), control2: P(r + 5, 3))
        ctx.addPath(thread)
        ctx.setStrokeColor(yarn)
        ctx.setLineWidth(1.5)
        ctx.setLineCap(.round)
        ctx.strokePath()

        ctx.saveGState()
        ctx.translateBy(x: 0, y: r)
        ctx.rotate(by: angle)
        let ball = CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r)
        ctx.setFillColor(yarn)
        ctx.fillEllipse(in: ball)
        ctx.saveGState()
        ctx.addEllipse(in: ball); ctx.clip()
        ctx.setStrokeColor(light)
        ctx.setLineWidth(1.3)
        for i in 0..<4 {
            let o = CGFloat(i) * 4.5 - 7
            ctx.addArc(center: P(-r * 1.4, o), radius: r * 1.5, startAngle: -0.9, endAngle: 0.9, clockwise: false)
            ctx.strokePath()
        }
        ctx.rotate(by: 1.9)
        for i in 0..<3 {
            let o = CGFloat(i) * 5 - 5
            ctx.addArc(center: P(-r * 1.6, o), radius: r * 1.7, startAngle: -0.7, endAngle: 0.7, clockwise: false)
            ctx.strokePath()
        }
        ctx.restoreGState()
        ctx.setStrokeColor(line)
        ctx.setLineWidth(1.4)
        ctx.strokeEllipse(in: ball)
        ctx.restoreGState()
    }
}

// MARK: - View mit Maus-Interaktion

final class ItemView: NSView {
    weak var item: DesktopItem?
    weak var manager: ItemManager?

    private var downAt: NSPoint?
    private var grab = CGPoint.zero
    private var dragging = false
    private var samples: [(CFTimeInterval, NSPoint)] = []

    override var isFlipped: Bool { false }
    override var isOpaque: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        layer?.contentsFormat = .RGBA8Uint
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext, let item = item else { return }
        let s = Settings.scale
        ctx.clear(bounds)
        ctx.translateBy(x: bounds.midX, y: DesktopItem.groundOffset * s)
        ctx.scaleBy(x: s, y: s)
        ItemRenderer.draw(ctx, item: item)
    }

    override func mouseDown(with event: NSEvent) {
        downAt = NSEvent.mouseLocation
        dragging = false
        samples = []
    }

    override func mouseDragged(with event: NSEvent) {
        guard let start = downAt, let item = item else { return }
        let m = NSEvent.mouseLocation
        if !dragging && hypot(m.x - start.x, m.y - start.y) > 3 {
            dragging = true
            grab = P(start.x - item.x, start.y - item.y)
            item.held = true
            item.vx = 0
            item.vy = 0
        }
        guard dragging else { return }
        item.x = m.x - grab.x
        item.y = m.y - grab.y
        samples.append((CACurrentMediaTime(), m))
        if samples.count > 6 { samples.removeFirst() }
        manager?.position(item)
    }

    /// Rechtsklick: kleines Menü – erst dort wird weggeräumt (bzw. das Geschenk eingesammelt)
    override func menu(for event: NSEvent) -> NSMenu? {
        guard let item = item, !dragging, !item.vanishing else { return nil }
        let name = tr(DesktopItem.displayTitle(item.kind).lowercased(), DesktopItem.displayTitle(item.kind))   // „Put away box“
        let title = item.kind == .gift ? tr("Pick up \(name)", "\(name) aufheben") : tr("Put away \(name)", "\(name) wegräumen")
        let menu = NSMenu()
        menu.addItem(ActionItem(title) { [weak self, weak item] in
            guard let item = item else { return }
            self?.manager?.remove(item)
        })
        return menu
    }

    override func mouseUp(with event: NSEvent) {
        guard let item = item else { return }
        if dragging {
            item.held = false
            if item.isToy, let first = samples.first, let last = samples.last, last.0 - first.0 > 0.005 {
                let dt = CGFloat(last.0 - first.0)
                item.vx = clamp((last.1.x - first.1.x) / dt, -1600, 1600)
                item.vy = clamp((last.1.y - first.1.y) / dt, -1200, 1200)
            }
            manager?.dropped(item)
        } else {
            manager?.clicked(item)
        }
        dragging = false
        downAt = nil
    }
}

// MARK: - Verwaltung

final class ItemManager: CatWorld {
    private(set) var items: [DesktopItem] = []
    private weak var catPanel: NSWindow?

    /// Futter wurde hingestellt / aufgefüllt
    var onFood: (() -> Void)?
    /// Spielzeug wurde geworfen oder angestupst
    var onBallMoved: (() -> Void)?
    /// Geschenk wurde eingesammelt
    var onGiftCollected: (() -> Void)?
    /// Ein Überraschungs-Möbel wurde per Rechtsklick weggeräumt
    var onFurnitureRemoved: (() -> Void)?
    /// Etwas hat sich geändert – speichern
    var onChange: (() -> Void)?

    private var hidden = false
    /// Spielzeug, das Büsi gerade im Auge hat
    private weak var activeToy: DesktopItem?

    init(catPanel: NSWindow, saved: [ItemSave]) {
        self.catPanel = catPanel
        // Nur Bleibendes kommt zurück: ein nicht eingesammeltes Geschenk (alte Körbchen fallen weg).
        for s in saved {
            guard let kind = DesktopItem.Kind(rawValue: s.kind), kind == .gift else { continue }
            let vf = visibleFrame(at: P(s.x, s.y + 5))
            add(kind: kind, x: clamp(s.x, vf.minX + 30, vf.maxX - 30), y: vf.minY, amount: s.amount)
        }
    }

    func item(_ k: DesktopItem.Kind) -> DesktopItem? { items.first { $0.kind == k && !$0.vanishing } }
    var furniture: DesktopItem? { items.first { $0.isFurniture && !$0.vanishing } }
    var bowl: DesktopItem? { item(.bowl) }
    var gift: DesktopItem? { item(.gift) }
    var toys: [DesktopItem] { items.filter { $0.isToy && !$0.vanishing } }

    var saves: [ItemSave] {
        items.filter { $0.kind == .gift && !$0.vanishing }
            .map { ItemSave(kind: $0.kind.rawValue, x: $0.x, y: $0.y, amount: $0.amount) }
    }

    var isAnimating: Bool { items.contains { $0.isMoving || $0.vanishing } }

    @discardableResult
    private func add(kind: DesktopItem.Kind, x: CGFloat, y: CGFloat, amount: CGFloat) -> DesktopItem {
        let item = DesktopItem(kind: kind, x: x, y: y, amount: amount)
        item.view.manager = self
        item.panel.setDesktopLevel()
        items.append(item)
        position(item)
        if !hidden { show(item) }
        return item
    }

    private func show(_ item: DesktopItem) {
        item.panel.orderFrontRegardless()
        restack()
    }

    /// Beim Fressen steckt Büsi den Kopf in den Napf: dann steht der Napf vor ihr.
    var bowlInFront = false {
        didSet { if bowlInFront != oldValue { restack() } }
    }

    /// Möbel unten, Spielzeug oben – Büsi steht davor (ausser beim Fressen vor dem Napf).
    func restack() {
        guard !hidden, let cat = catPanel, cat.isVisible else { return }
        for i in items.sorted(by: { DesktopItem.rank($0.kind) < DesktopItem.rank($1.kind) }) {
            i.panel.order(.below, relativeTo: cat.windowNumber)
        }
        if bowlInFront, let b = bowl { b.panel.order(.above, relativeTo: cat.windowNumber) }
    }

    // MARK: Aktionen

    /// Napf hinstellen oder auffüllen.
    func feed(nearX x: CGFloat, groundY: CGFloat) {
        if let b = bowl {
            b.amount = 100
            b.untouched = 0
            b.dirty = true
        } else {
            add(kind: .bowl, x: x, y: groundY, amount: 100)
        }
        onFood?()
    }

    /// Einen Gegenstand hinstellen (je Art nur einmal). Spielzeug fällt von oben herein.
    @discardableResult
    func place(_ kind: DesktopItem.Kind, nearX x: CGFloat, groundY: CGFloat) -> DesktopItem? {
        guard item(kind) == nil else { return nil }
        let drop: CGFloat = DesktopItem.toyKinds.contains(kind) ? DesktopItem.phys(kind).drop : 0
        let it = add(kind: kind, x: x, y: groundY + drop, amount: CGFloat(Int.random(in: 0..<6)))
        if drop > 0 { it.vy = 40 }
        return it
    }

    /// Langsam ausblenden und dann wegräumen.
    func vanish(_ item: DesktopItem) {
        guard !item.vanishing else { return }
        item.vanishing = true
        if activeToy === item { activeToy = nil }
    }

    func setHidden(_ h: Bool) {
        hidden = h
        for i in items {
            if h { i.panel.orderOut(nil) } else { show(i) }
        }
    }

    func screensChanged() {
        for i in items {
            i.resting = false
            let vf = visibleFrame(at: P(i.x, i.y + 5))
            i.x = clamp(i.x, vf.minX + 20, vf.maxX - 20)
            i.y = vf.minY
            position(i)
        }
    }

    // MARK: Maus

    func clicked(_ item: DesktopItem) {
        item.untouched = 0
        switch item.kind {
        case _ where item.isToy:
            let ph = DesktopItem.phys(item.kind)
            item.vx = (Bool.random() ? 1 : -1) * .random(in: 140...260) * ph.kickX
            item.vy = 120 * ph.kickY
            item.resting = false
            onBallMoved?()
        case .gift:
            vanish(item)
            onGiftCollected?()
            onChange?()
        default:
            break
        }
    }

    /// Rechtsklick: Geschenk einsammeln, alles andere verblasst.
    func remove(_ item: DesktopItem) {
        guard !item.vanishing else { return }
        if item.kind == .gift { clicked(item); return }
        vanish(item)
        if item.isFurniture { onFurnitureRemoved?() }
    }

    func dropped(_ item: DesktopItem) {
        if item.isToy && abs(item.vx) > 60 { onBallMoved?() }
    }

    // MARK: Physik & Darstellung

    func update(dt: CGFloat) {
        let s = Settings.scale
        for i in items where i.vanishing {
            i.panel.alphaValue = max(0, i.panel.alphaValue - dt * 1.2)
        }
        for i in items where i.vanishing && i.panel.alphaValue <= 0 { i.panel.orderOut(nil) }
        items.removeAll { $0.vanishing && $0.panel.alphaValue <= 0 }

        for i in items where !i.held && !i.vanishing {
            i.untouched = i.isMoving ? 0 : i.untouched + dt
            // Napf leer gefressen oder Spielzeug liegen gelassen → verschwindet von selbst
            if i.kind == .bowl && ((i.amount <= 0 && i.untouched > 3) || i.untouched > 600) { vanish(i) }
            if i.isToy && i.untouched > 120 { vanish(i) }

            if i.kind == .sunbeam {
                // wandert langsam mit der Sonne – und ist irgendwann weg
                i.x += (Int(i.amount) % 2 == 0 ? 1 : -1) * 1.4 * s * dt
                position(i)
                let vf = visibleFrame(at: P(i.x, i.y + 5))
                var gone = i.x < vf.minX + 60 * s || i.x > vf.maxX - 60 * s
                // nicht hinter das Dock wandern (sonst rutscht Büsi hinterher)
                if let sc = NSScreen.screens.first(where: { $0.frame.contains(P(i.x, i.y + 5)) }),
                   let d = DesktopWorld.dockPlatform(sc), i.x > d.minX - 70 * s, i.x < d.maxX + 70 * s { gone = true }
                if gone { vanish(i); onChange?() }
                continue
            }
            if i.resting && !i.isMoving { continue }
            let vf = visibleFrame(at: P(i.x, max(i.y, 0) + 5))
            let ground = vf.minY
            let wasMoving = i.isMoving
            let g = DesktopItem.phys(i.kind).gravity
            if i.y > ground + 0.5 || i.vy > 0 {
                i.vy -= 2000 * g * dt
                if g < 1 {   // schwebt hin und her herab
                    i.vy = max(i.vy, -75)
                    i.vx += sin(CGFloat(CACurrentMediaTime()) * 2.4 + i.amount) * 260 * dt
                    i.angle = clamp(i.vx * 0.006, -0.5, 0.5)
                    i.dirty = true
                }
                i.y += i.vy * dt
                if i.y <= ground {
                    i.y = ground
                    let ph = DesktopItem.phys(i.kind)
                    if i.isToy && i.vy < -ph.minBounce {
                        i.vy = -i.vy * ph.bounce
                        if ph.jitter > 0 { i.vx += .random(in: -ph.jitter...ph.jitter) }
                        if i.kind == .spring { i.angle = -0.45 }          // Feder staucht sich
                    } else {
                        i.vy = 0
                    }
                }
            } else {
                i.y = ground
                i.vy = 0
            }
            if i.isToy && !i.rollsFlag && i.angle != 0 {
                // Fisch zappelt, Feder federt zurück
                i.angle = i.kind == .spring ? i.angle * exp(-9 * dt) : clamp(i.vx * 0.0012, -0.5, 0.5) + sin(CGFloat(CACurrentMediaTime()) * 18) * min(0.25, abs(i.vx) / 600)
                if abs(i.angle) < 0.01 { i.angle = 0 }
                i.dirty = true
            }
            if i.isToy && i.vx != 0 {
                i.x += i.vx * dt
                let onGround = i.y <= ground + 0.5
                i.vx *= exp((onGround ? -DesktopItem.phys(i.kind).friction : -0.2) * dt)
                if onGround && abs(i.vx) < 6 { i.vx = 0 }
                let r = DesktopItem.yarnRadius * s
                if i.x < vf.minX + r { i.x = vf.minX + r; i.vx = abs(i.vx) * 0.6 }
                if i.x > vf.maxX - r { i.x = vf.maxX - r; i.vx = -abs(i.vx) * 0.6 }
                // Am Dock prallt Spielzeug ab – dahinter sähe man es nicht
                if let sc = NSScreen.screens.first(where: { $0.frame.contains(P(i.x, i.y + 5)) }),
                   let d = DesktopWorld.dockPlatform(sc), i.y < d.y {
                    let lo = d.minX - 6 - r, hi = d.maxX + 6 + r
                    if i.x > lo && i.x < hi {
                        if i.x - lo < hi - i.x { i.x = lo; i.vx = -abs(i.vx) * 0.5 } else { i.x = hi; i.vx = abs(i.vx) * 0.5 }
                    }
                }
                if i.rollsFlag { i.angle -= i.vx * dt / r } else if i.kind == .fish { i.angle = clamp(i.vx * 0.0012, -0.5, 0.5) + 0.02 }
                i.dirty = true
            }
            if wasMoving || i.isMoving { position(i) }
            i.resting = !i.isMoving && i.y <= ground + 0.5
        }
        for i in items where i.dirty {
            i.view.needsDisplay = true
            i.dirty = false
        }
    }

    func position(_ item: DesktopItem) {
        let s = Settings.scale
        let w = DesktopItem.canvas(item.kind).width * s
        item.panel.setFrameOrigin(NSPoint(x: (item.x - w / 2).rounded(), y: (item.y - DesktopItem.groundOffset * s).rounded()))
    }

    // MARK: CatWorld

    func foodBowl() -> (x: CGFloat, y: CGFloat, amount: CGFloat)? {
        guard let b = bowl, !b.held else { return nil }
        return (b.x, b.y, b.amount)
    }

    func ball(near x: CGFloat) -> (x: CGFloat, y: CGFloat, vx: CGFloat)? {
        let free = toys.filter { !$0.held }
        if let a = activeToy, free.contains(where: { $0 === a }) {
            // beim aktuellen Spielzeug bleiben, solange es nicht viel weiter weg ist als ein anderes
            let other = free.filter { $0 !== a }.map { abs($0.x - x) }.min() ?? .infinity
            if abs(a.x - x) < other + 300 { return (a.x, a.y, a.vx) }
        }
        guard let t = free.min(by: { abs($0.x - x) < abs($1.x - x) }) else { return nil }
        activeToy = t
        return (t.x, t.y, t.vx)
    }

    var toyName: String { DesktopItem.title(activeToy?.kind ?? .yarn) }

    func spot(_ kind: DesktopItem.Kind) -> (x: CGFloat, y: CGFloat)? {
        guard let i = item(kind), !i.held, !i.isMoving else { return nil }
        return (i.x, i.y)
    }

    func obstacles() -> [(kind: DesktopItem.Kind, x: CGFloat, y: CGFloat)] {
        items.filter { !$0.isToy && !$0.vanishing && !$0.held }.map { ($0.kind, $0.x, $0.y) }
    }

    func eat(_ amount: CGFloat) -> CGFloat {
        guard let b = bowl, b.amount > 0 else { return 0 }
        let got = min(amount, b.amount)
        let before = Int(b.amount / 4)
        b.amount -= got
        b.untouched = 0
        if Int(b.amount / 4) != before { b.dirty = true }
        if b.amount <= 0.01 { b.amount = 0; b.dirty = true }
        return got
    }

    func kickBall(vx: CGFloat, vy: CGFloat) {
        guard let t = activeToy ?? toys.first else { return }
        let ph = DesktopItem.phys(t.kind)
        t.vx = vx * ph.kickX
        t.vy = vy * ph.kickY
        t.resting = false
        t.untouched = 0
    }

    var hasGift: Bool { gift != nil }

    func placeGift(x: CGFloat, y: CGFloat, variant: Int) {
        guard gift == nil else { return }
        let g = add(kind: .gift, x: x, y: y + 30, amount: CGFloat(variant))
        g.vy = 80
        onChange?()
    }
}

// MARK: - Weitere Spielzeuge

extension ItemRenderer {
    private static func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> CGColor { CGColor(red: r, green: g, blue: b, alpha: 1) }
    private static func shadow(_ ctx: CGContext, _ w: CGFloat) {
        ctx.setFillColor(Palette.shadow)
        ctx.fillEllipse(in: CGRect(x: -w / 2, y: -2, width: w, height: 4))
    }
    private static func outline(_ ctx: CGContext, _ line: CGColor, _ w: CGFloat = 1.2) {
        ctx.setStrokeColor(line); ctx.setLineWidth(w); ctx.setLineJoin(.round); ctx.setLineCap(.round)
    }

    /// Bunte Feder – schwebt langsam herab
    static func drawFeather(_ ctx: CGContext, angle: CGFloat, variant: Int) {
        let (base, light, line) = toyColors(variant + 2)
        shadow(ctx, 26)
        ctx.saveGState()
        ctx.translateBy(x: 0, y: 6)
        ctx.rotate(by: angle + 0.12)
        let vane = CGMutablePath()
        vane.move(to: P(-12, 0))
        vane.addCurve(to: P(16, 3), control1: P(-6, 9), control2: P(8, 9))
        vane.addCurve(to: P(-12, 0), control1: P(8, -4), control2: P(-4, -5))
        ctx.addPath(vane)
        ctx.setFillColor(base); outline(ctx, line); ctx.drawPath(using: .fillStroke)
        ctx.saveGState(); ctx.addPath(vane); ctx.clip()
        ctx.setStrokeColor(light); ctx.setLineWidth(1)
        for k in 0..<6 {
            let x = -8 + CGFloat(k) * 4
            ctx.strokeLineSegments(between: [P(x, 1.5), P(x + 3, 7), P(x, 1.5), P(x + 3, -4)])
        }
        ctx.restoreGState()
        let shaft = CGMutablePath()
        shaft.move(to: P(-17, -2)); shaft.addQuadCurve(to: P(16, 3), control: P(0, 3))
        ctx.addPath(shaft); outline(ctx, line, 1.1); ctx.strokePath()
        ctx.restoreGState()
    }

    /// Weinkorken mit Sprenkeln
    static func drawCork(_ ctx: CGContext, angle: CGFloat) {
        shadow(ctx, 22)
        ctx.saveGState()
        ctx.translateBy(x: 0, y: 6)
        ctx.rotate(by: angle * 0.5)
        let body = CGMutablePath()
        body.move(to: P(-10, -5)); body.addLine(to: P(9, -5.6)); body.addLine(to: P(9, 5.6)); body.addLine(to: P(-10, 5)); body.closeSubpath()
        ctx.addPath(body)
        ctx.setFillColor(rgb(0.86, 0.68, 0.46)); outline(ctx, rgb(0.52, 0.36, 0.22)); ctx.drawPath(using: .fillStroke)
        ctx.setFillColor(rgb(0.66, 0.47, 0.28))
        for p in [P(-6, 2), P(-2, -2.5), P(2, 2.5), P(5, -1), P(-7, -2), P(0, 0.5)] {
            ctx.fillEllipse(in: ellipseRect(p, 1.4, 1.1))
        }
        let end = ellipseRect(P(9, 0), 4, 11.2)
        ctx.setFillColor(rgb(0.62, 0.20, 0.30)); ctx.fillEllipse(in: end)          // Weinrand
        outline(ctx, rgb(0.52, 0.36, 0.22)); ctx.strokeEllipse(in: end)
        ctx.restoreGState()
    }

    /// Haargummi – hüpft und rollt
    static func drawHairTie(_ ctx: CGContext, angle: CGFloat, variant: Int) {
        let (base, light, line) = toyColors(variant + 4)
        shadow(ctx, 16)
        ctx.saveGState()
        ctx.translateBy(x: 0, y: 7.5)
        ctx.rotate(by: angle)
        let ring = ellipseRect(P(0, 0), 13, 13)
        ctx.setStrokeColor(line); ctx.setLineWidth(5.2); ctx.strokeEllipse(in: ring)
        ctx.setStrokeColor(base); ctx.setLineWidth(3.4); ctx.strokeEllipse(in: ring)
        ctx.setStrokeColor(light); ctx.setLineWidth(1.6)
        ctx.addArc(center: .zero, radius: 6.5, startAngle: 2.1, endAngle: 3.1, clockwise: false); ctx.strokePath()
        ctx.setFillColor(rgb(0.80, 0.80, 0.84))                                    // Metallklammer
        ctx.fill(CGRect(x: -1.6, y: -8.4, width: 3.2, height: 3.6))
        ctx.restoreGState()
    }

    /// Roter Kronkorken mit Schweizerkreuz – rutscht weit
    static func drawCap(_ ctx: CGContext, angle: CGFloat) {
        shadow(ctx, 18)
        ctx.saveGState()
        ctx.translateBy(x: 0, y: 2)
        ctx.rotate(by: angle * 0.4)
        let line = rgb(0.45, 0.10, 0.10)
        let rim = CGMutablePath()
        rim.move(to: P(-8, 4))
        for k in 0...8 { rim.addLine(to: P(-8 + CGFloat(k) * 2, k % 2 == 0 ? 0 : 1.2)) }
        rim.addLine(to: P(8, 4)); rim.closeSubpath()
        ctx.addPath(rim); ctx.setFillColor(rgb(0.72, 0.12, 0.14)); outline(ctx, line); ctx.drawPath(using: .fillStroke)
        let top = ellipseRect(P(0, 4), 16, 6)
        ctx.setFillColor(rgb(0.86, 0.16, 0.18)); ctx.fillEllipse(in: top)
        outline(ctx, line); ctx.strokeEllipse(in: top)
        ctx.setFillColor(rgb(1, 1, 1))
        ctx.fill(CGRect(x: -0.8, y: 2.6, width: 1.6, height: 2.8))
        ctx.fill(CGRect(x: -2.2, y: 3.6, width: 4.4, height: 0.9))
        ctx.restoreGState()
    }

    /// Kleines Kissen mit Katzenminze-Blättern
    static func drawCatnip(_ ctx: CGContext, angle: CGFloat) {
        shadow(ctx, 22)
        ctx.saveGState()
        ctx.translateBy(x: 0, y: 6.5)
        ctx.rotate(by: angle * 0.5)
        let r = CGRect(x: -10, y: -6, width: 20, height: 12.5)
        let pillow = CGPath(roundedRect: r, cornerWidth: 5, cornerHeight: 5, transform: nil)
        ctx.addPath(pillow)
        ctx.setFillColor(rgb(0.93, 0.90, 0.80)); outline(ctx, rgb(0.48, 0.42, 0.34)); ctx.drawPath(using: .fillStroke)
        ctx.setStrokeColor(rgb(0.70, 0.62, 0.50)); ctx.setLineWidth(0.8); ctx.setLineDash(phase: 0, lengths: [1.4, 1.4])
        ctx.addPath(CGPath(roundedRect: r.insetBy(dx: 2, dy: 2), cornerWidth: 3.5, cornerHeight: 3.5, transform: nil)); ctx.strokePath()
        ctx.setLineDash(phase: 0, lengths: [])
        for (p, a) in [(P(-3.5, 0.5), CGFloat(0.6)), (P(3.5, -0.5), CGFloat(-0.5))] {
            ctx.saveGState(); ctx.translateBy(x: p.x, y: p.y); ctx.rotate(by: a)
            let leaf = CGMutablePath()
            leaf.move(to: P(0, -3.5)); leaf.addQuadCurve(to: P(0, 3.5), control: P(3.2, 0)); leaf.addQuadCurve(to: P(0, -3.5), control: P(-3.2, 0))
            ctx.addPath(leaf); ctx.setFillColor(rgb(0.42, 0.72, 0.42)); ctx.fillPath()
            ctx.setStrokeColor(rgb(0.28, 0.52, 0.30)); ctx.setLineWidth(0.7)
            ctx.strokeLineSegments(between: [P(0, -3), P(0, 3)])
            ctx.restoreGState()
        }
        ctx.restoreGState()
    }

    /// Pingpongball – springt wie verrückt
    static func drawPingpong(_ ctx: CGContext, angle: CGFloat, variant: Int) {
        let r: CGFloat = 6.5
        let orange = variant % 2 == 0
        shadow(ctx, 12)
        ctx.saveGState()
        ctx.translateBy(x: 0, y: r)
        ctx.rotate(by: angle)
        let ball = ellipseRect(.zero, 2 * r, 2 * r)
        ctx.setFillColor(orange ? rgb(1, 0.62, 0.25) : rgb(0.99, 0.99, 0.97)); ctx.fillEllipse(in: ball)
        outline(ctx, orange ? rgb(0.62, 0.34, 0.10) : rgb(0.55, 0.55, 0.58)); ctx.strokeEllipse(in: ball)
        ctx.setStrokeColor(orange ? rgb(0.80, 0.42, 0.12) : rgb(0.80, 0.80, 0.82)); ctx.setLineWidth(0.8)
        ctx.addArc(center: .zero, radius: r * 0.7, startAngle: -0.4, endAngle: 0.9, clockwise: false); ctx.strokePath()
        ctx.restoreGState()
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.75))
        ctx.fillEllipse(in: ellipseRect(P(-2.2, r + 2.6), 2.6, 2))
    }

    /// Plüsch-Erdbeere
    static func drawStrawberry(_ ctx: CGContext, angle: CGFloat) {
        shadow(ctx, 20)
        ctx.saveGState()
        ctx.translateBy(x: 0, y: 9)
        ctx.rotate(by: angle)
        let body = CGMutablePath()
        body.move(to: P(0, -9))
        body.addCurve(to: P(0, 6.5), control1: P(13, -3), control2: P(10, 8))
        body.addCurve(to: P(0, -9), control1: P(-10, 8), control2: P(-13, -3))
        ctx.addPath(body)
        ctx.setFillColor(rgb(0.92, 0.26, 0.32)); outline(ctx, rgb(0.55, 0.12, 0.16)); ctx.drawPath(using: .fillStroke)
        ctx.setFillColor(rgb(1, 0.88, 0.45))
        for p in [P(-4, 2), P(0, 3.5), P(4, 2), P(-2.5, -2), P(2.5, -2), P(0, -5.5), P(-5.5, -1), P(5.5, -1)] {
            ctx.fillEllipse(in: ellipseRect(p, 1.3, 1.6))
        }
        ctx.setFillColor(rgb(0.36, 0.70, 0.38)); outline(ctx, rgb(0.20, 0.45, 0.24), 0.9)
        for a in stride(from: CGFloat(-1.1), through: 1.1, by: 0.55) {
            ctx.saveGState(); ctx.translateBy(x: 0, y: 6.8); ctx.rotate(by: CGFloat(a))
            let leaf = CGMutablePath()
            leaf.move(to: P(0, 0)); leaf.addQuadCurve(to: P(0, 5), control: P(2.6, 2.5)); leaf.addQuadCurve(to: P(0, 0), control: P(-2.6, 2.5))
            ctx.addPath(leaf); ctx.drawPath(using: .fillStroke)
            ctx.restoreGState()
        }
        ctx.restoreGState()
    }

    /// Flauschiger Pompon
    static func drawPompom(_ ctx: CGContext, angle: CGFloat, variant: Int) {
        let (base, light, line) = toyColors(variant + 3)
        let r: CGFloat = 9
        shadow(ctx, 18)
        ctx.saveGState()
        ctx.translateBy(x: 0, y: r)
        ctx.rotate(by: angle)
        let fluff = CGMutablePath()
        let n = 16
        for k in 0..<n {
            let a = CGFloat(k) / CGFloat(n) * 2 * .pi, a2 = (CGFloat(k) + 0.5) / CGFloat(n) * 2 * .pi
            let p = P(cos(a) * r, sin(a) * r), c = P(cos(a2) * (r + 2.6), sin(a2) * (r + 2.6))
            if k == 0 { fluff.move(to: p) }
            let a3 = CGFloat(k + 1) / CGFloat(n) * 2 * .pi
            fluff.addQuadCurve(to: P(cos(a3) * r, sin(a3) * r), control: c)
        }
        fluff.closeSubpath()
        ctx.addPath(fluff); ctx.setFillColor(base); outline(ctx, line, 1); ctx.drawPath(using: .fillStroke)
        ctx.setStrokeColor(light); ctx.setLineWidth(1)
        for k in 0..<7 {
            let a = CGFloat(k) * 0.9
            ctx.strokeLineSegments(between: [P(cos(a) * 2, sin(a) * 2), P(cos(a) * 6.5, sin(a) * 6.5)])
        }
        ctx.restoreGState()
    }

    /// Weicher Stoffwürfel
    static func drawDice(_ ctx: CGContext, angle: CGFloat) {
        shadow(ctx, 16)
        ctx.saveGState()
        ctx.translateBy(x: 0, y: 7)
        ctx.rotate(by: angle)
        let r = CGRect(x: -7, y: -7, width: 14, height: 14)
        ctx.addPath(CGPath(roundedRect: r, cornerWidth: 3.5, cornerHeight: 3.5, transform: nil))
        ctx.setFillColor(rgb(0.99, 0.97, 0.94)); outline(ctx, rgb(0.50, 0.46, 0.44)); ctx.drawPath(using: .fillStroke)
        ctx.setFillColor(rgb(0.85, 0.25, 0.35))
        for p in [P(-3.6, -3.6), P(3.6, 3.6), P(0, 0), P(-3.6, 3.6), P(3.6, -3.6)] {
            ctx.fillEllipse(in: ellipseRect(p, 2.6, 2.6))
        }
        ctx.restoreGState()
    }

    /// Glänzende Kastanie
    static func drawChestnut(_ ctx: CGContext, angle: CGFloat) {
        shadow(ctx, 18)
        ctx.saveGState()
        ctx.translateBy(x: 0, y: 8)
        ctx.rotate(by: angle)
        let nut = CGMutablePath()
        nut.move(to: P(0, 8.5))
        nut.addCurve(to: P(0, -8), control1: P(12, 7), control2: P(11, -8))
        nut.addCurve(to: P(0, 8.5), control1: P(-11, -8), control2: P(-12, 7))
        ctx.addPath(nut)
        ctx.setFillColor(rgb(0.52, 0.27, 0.14)); outline(ctx, rgb(0.28, 0.14, 0.07)); ctx.drawPath(using: .fillStroke)
        ctx.saveGState(); ctx.addPath(nut); ctx.clip()
        ctx.setFillColor(rgb(0.85, 0.74, 0.55))
        ctx.fillEllipse(in: ellipseRect(P(0, -9), 18, 8))                         // heller Boden
        ctx.restoreGState()
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.45))
        ctx.fillEllipse(in: ellipseRect(P(-3.5, 3), 3, 4.5))                       // Glanz
        ctx.restoreGState()
    }
}
