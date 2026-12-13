import AppKit

// MARK: - Farben

enum Palette {
    /// Fell der aktuellen Katze (Variante wählbar)
    static var coat: Coat = CoatVariant.orange.coat {
        didSet { outline = soften(coat.outline, toward: coat.fur) }
    }

    static var fur: CGColor { coat.fur }
    static var furShade: CGColor { coat.furShade }
    /// Kontur etwas weicher: ein Fünftel Fellfarbe beigemischt
    private(set) static var outline: CGColor = soften(CoatVariant.orange.coat.outline, toward: CoatVariant.orange.coat.fur)
    static var cream: CGColor { coat.cream }
    static var innerEar: CGColor { coat.innerEar }
    static var nose: CGColor { coat.nose }
    static var whisker: CGColor { coat.whisker }
    static var blush: CGColor { CGColor(red: 1.00, green: 0.52, blue: 0.58, alpha: min(0.75, coat.blush * 1.6)) }

    private static func soften(_ a: CGColor, toward b: CGColor) -> CGColor {
        guard let x = a.converted(to: CGColorSpace(name: CGColorSpace.sRGB)!, intent: .defaultIntent, options: nil)?.components,
              let y = b.converted(to: CGColorSpace(name: CGColorSpace.sRGB)!, intent: .defaultIntent, options: nil)?.components,
              x.count >= 3, y.count >= 3 else { return a }
        let k: CGFloat = 0.22
        return CGColor(red: x[0] + (y[0] - x[0]) * k, green: x[1] + (y[1] - x[1]) * k, blue: x[2] + (y[2] - x[2]) * k, alpha: 1)
    }
    /// Textfarbe für Sprechblasen & z-z-z (unabhängig vom Fell)
    static let ink       = CGColor(red: 0.50, green: 0.27, blue: 0.12, alpha: 1)
    static let eye       = CGColor(red: 0.16, green: 0.11, blue: 0.09, alpha: 1)
    static let mouthIn   = CGColor(red: 0.55, green: 0.18, blue: 0.24, alpha: 1)
    static let tongue    = CGColor(red: 1.00, green: 0.55, blue: 0.62, alpha: 1)
    static let shadow    = CGColor(red: 0, green: 0, blue: 0, alpha: 0.16)
    static let white     = CGColor(red: 1, green: 1, blue: 1, alpha: 1)
}

@inline(__always) func ellipseRect(_ c: CGPoint, _ w: CGFloat, _ h: CGFloat) -> CGRect {
    CGRect(x: c.x - w / 2, y: c.y - h / 2, width: w, height: h)
}

/// Zeichnet Büsi prozedural mit Core Graphics.
/// Koordinatensystem: Ursprung = Bodenpunkt unter der Katze, y nach oben,
/// Katze schaut nach rechts (+x). Eine Einheit ≈ ein Punkt bei Grösse „Mittel“.
enum CatRenderer {

    static func draw(_ ctx: CGContext, pose p: Pose, anim a: AnimState) {
        let t = a.time

        func mix(_ sit: CGFloat, _ stand: CGFloat, _ curl: CGFloat) -> CGFloat {
            lerp(lerp(sit, stand, p.stand), curl, p.curl)
        }
        func mixP(_ sit: CGPoint, _ stand: CGPoint, _ curl: CGPoint) -> CGPoint {
            lerp(lerp(sit, stand, p.stand), curl, p.curl)
        }
        func mod(_ v: CGPoint, _ stretch: CGPoint, _ eat: CGPoint, _ held: CGPoint) -> CGPoint {
            lerp(lerp(lerp(v, stretch, p.stretch), eat, p.eat), held, p.held)
        }
        func modv(_ v: CGFloat, _ stretch: CGFloat, _ eat: CGFloat, _ held: CGFloat) -> CGFloat {
            lerp(lerp(lerp(v, stretch, p.stretch), eat, p.eat), held, p.held)
        }

        // Atmen & Laufwippen
        let br = sin(a.breathPhase)
        let bob = abs(sin(a.walkPhase)) * 1.6 * a.gait

        // Schatten (bleibt am Boden bzw. auf dem Bett)
        do {
            let air = max(clamp(a.hop / 60, 0, 0.7), a.airborne)
            let w = mix(58, 72, 82) * (1 - p.held * 0.5) * (1 - air) * (1 - p.climb)
            ctx.setFillColor(Palette.shadow.copy(alpha: 0.16 * (1 - p.held * 0.6) * (1 - air))!)
            ctx.fillEllipse(in: ellipseRect(P(-2, a.groundLift), w + br * 0.8, 8))
        }

        ctx.saveGState()
        if p.climb > 0.01 {
            // Klettern: die ganze Katze um 90° gedreht, Pfoten an der Fensterkante
            ctx.translateBy(x: 0, y: 45)
            ctx.rotate(by: p.climb * .pi / 2)
            ctx.translateBy(x: 0, y: -45)
        }
        ctx.translateBy(x: 0, y: p.held * 16 + a.groundLift + a.hop)   // Hochheben, Bett, Sprung

        // --- Körper-Geometrie
        var bc = mod(mixP(P(-6, 24), P(-5, 25), P(-2, 16)), P(-4, 22), P(-7, 23), P(0, 36))
        let chub = Palette.coat.chubby
        var bw = modv(mix(44, 56, 68), 60, 56, 32) * (1 + 0.12 * chub)
        var bh = modv(mix(43, 32, 31), 28, 31, 48) * (1 + 0.08 * chub)
        let bodyRot = (-0.22 * p.stretch - 0.1 * p.eat) * (1 - p.held)
        // Brotlaib: tief, breit, rund
        bc = lerp(bc, P(-4, 17), p.loaf)
        bw = lerp(bw, 62, p.loaf)
        bh = lerp(bh, 32, p.loaf)
        // Bauch nach oben: etwas flacher, Kopf seitlich daneben
        bc = lerp(bc, P(-4, 15), p.belly)
        bh = lerp(bh, 28, p.belly)
        bc.y += bob + 9 * p.arch
        bh += 4 * p.arch
        bh *= 1 + 0.035 * br
        bw *= 1 + 0.015 * br

        // --- Kopf-Geometrie
        var hc = mod(mixP(P(6, 59), P(25, 48), P(22, 22)), P(29, 30), P(35, 25), P(0, 70))
        hc.y += bob * 0.6 + br * 0.8 * (1 - p.curl) - p.headDrop * 7
        hc.y += sin(t * 9) * 1.1 * p.eat               // kauen
        hc.y += 6 * p.arch - 2 * p.groom
        hc.x += 2 * p.groom
        hc = lerp(hc, P(20, 37), p.loaf)
        hc = lerp(hc, P(27, 17), p.belly)
        let tilt = p.headTilt - p.curl * 0.2 + p.headDrop * 0.12 - p.eat * 0.12 - p.groom * 0.15 + p.belly * 0.55 - p.climb * 1.25
        let headScale = mix(1.16, 1.14, 1.04) * (1 + 0.05 * Palette.coat.chubby)   // Kätzchen: grosser Kopf

        // --- Beine: [hinten-fern, vorne-fern, hinten-nah, vorne-nah]
        let phases: [CGFloat] = [0, .pi, .pi, 0]
        let sitLegs:  [(CGPoint, CGPoint)] = [(P(-16, 14), P(-12, 4)), (P(12, 22), P(13, 4)), (P(-12, 12), P(-4, 4)), (P(5, 22), P(5, 4))]
        let standLegs: [(CGPoint, CGPoint)] = [(P(-17, 20), P(-17, 4)), (P(13, 20), P(14, 4)), (P(-24, 20), P(-24, 4)), (P(6, 20), P(6, 4))]
        let curlLegs: [(CGPoint, CGPoint)] = [(P(-22, 10), P(-20, 7)), (P(28, 9), P(33, 6)), (P(-14, 9), P(-10, 5)), (P(20, 8), P(26, 5))]
        let stretchLegs: [(CGPoint, CGPoint)] = [(P(-22, 30), P(-22, 4)), (P(18, 20), P(38, 4)), (P(-30, 30), P(-30, 4)), (P(12, 20), P(32, 4))]
        let eatLegs: [(CGPoint, CGPoint)] = [(P(-22, 26), P(-21, 4)), (P(14, 24), P(19, 4)), (P(-30, 26), P(-30, 4)), (P(8, 24), P(13, 4))]
        let heldLegs: [(CGPoint, CGPoint)] = [(P(-6, 26), P(-6, 6)), (P(6, 36), P(8, 18)), (P(-10, 26), P(-11, 4)), (P(2, 36), P(3, 17))]

        var legs: [(CGPoint, CGPoint)] = []
        for i in 0..<4 {
            let ph = a.walkPhase + phases[i]
            var sTop = standLegs[i].0
            var sFoot = standLegs[i].1
            sTop.y += bob
            sFoot.x += sin(ph) * 8 * a.gait
            sFoot.y += max(0, cos(ph)) * 5 * a.gait
            var hFoot = heldLegs[i].1
            hFoot.x += sin(t * 2.5 + CGFloat(i)) * 2
            var top = mod(mixP(sitLegs[i].0, sTop, curlLegs[i].0), stretchLegs[i].0, eatLegs[i].0, heldLegs[i].0)
            top.y += 9 * p.arch
            let foot = mod(mixP(sitLegs[i].1, sFoot, curlLegs[i].1), stretchLegs[i].1, eatLegs[i].1, hFoot)
            legs.append((top, foot))
        }
        // Milchtritt: Vorderpfoten treten abwechselnd
        if p.knead > 0.01 {
            legs[1].1.y += max(0, sin(t * 6)) * 5 * p.knead
            legs[3].1.y += max(0, sin(t * 6 + .pi)) * 5 * p.knead
        }
        // Brotlaib: Beine unter dem Körper, nur die vorderen Pfötchen gucken raus
        if p.loaf > 0.01 {
            let tuck: [(CGPoint, CGPoint)] = [(P(-20, 12), P(-18, 6)), (P(14, 12), P(20, 5)), (P(-24, 12), P(-22, 6)), (P(8, 12), P(15, 5))]
            for i in 0..<4 { legs[i] = (lerp(legs[i].0, tuck[i].0, p.loaf), lerp(legs[i].1, tuck[i].1, p.loaf)) }
        }
        // Bauch nach oben: alle vier Pfötchen in die Luft
        if p.belly > 0.01 {
            let up: [(CGPoint, CGPoint)] = [(P(-22, 20), P(-27, 30)), (P(8, 22), P(10, 32)), (P(-14, 21), P(-16, 32)), (P(14, 22), P(19, 31))]
            for i in 0..<4 {
                var f = up[i].1
                f.y += sin(t * 0.9 + CGFloat(i)) * 0.8
                legs[i] = (lerp(legs[i].0, up[i].0, p.belly), lerp(legs[i].1, f, p.belly))
            }
        }
        // Pfote nach vorn schlagen
        if p.paw > 0.01 {
            let top = legs[3].0
            legs[3].1 = lerp(legs[3].1, P(top.x + 17, top.y - 3), p.paw)
        }
        // Pfote zum Mund (putzen) – mit kleinen Leckbewegungen
        if p.groom > 0.01 {
            legs[3].1 = lerp(legs[3].1, P(14, 49 + sin(t * 7) * 3), p.groom)
        }

        // --- Schwanz
        let sway = sin(a.tailPhase) * p.tailEnergy
        let curlTip = sin(t * 1.3) * 0.5 + 0.5
        let tailSit   = [P(-24, 10), P(-40, 2), P(-14, -3), P(20 + sway * 3, 3 + abs(sway) * 5)]
        var tailStand = [P(-31, 29), P(-47, 37), P(-42 + sway * 8, 60), P(-33 + sway * 12, 68 - curlTip * 3)]
        if p.tailHook > 0.01 {
            // Fragezeichen: senkrecht nach oben, die Spitze biegt sich um
            let hook = [P(-31, 29), P(-38, 72), P(-20 + sway * 3, 84), P(-22 + sway * 3, 71)]
            for i in 0..<4 { tailStand[i] = lerp(tailStand[i], hook[i], p.tailHook) }
        }
        let tailCurl  = [P(-34, 14), P(-46, 0), P(0, -4), P(32 + sway * 2, 6)]
        let tailStr   = [P(-36, 40), P(-46, 56), P(-40, 74), P(-30 + sway * 6, 82)]
        let tailHeld  = [P(-4, 16), P(-6, 2), P(0, -6), P(4 + sway * 4, -12)]
        // Der Schwanz wechselt schneller nach hinten als der Körper aufsteht – sonst kreuzt er den Bauch.
        let ts = clamp((p.stand - 0.1) * 2.5, 0, 1)
        var tail: [CGPoint] = []
        for i in 0..<4 {
            let v = mod(lerp(lerp(tailSit[i], tailStand[i], ts), tailCurl[i], p.curl), tailStr[i], tailStand[i], tailHeld[i])
            tail.append(lerp(v, tailStr[i], p.arch))
        }
        let tailInFront = ts < 0.5 && p.held < 0.5 && p.stretch < 0.5 && p.eat < 0.5 && p.arch < 0.5

        // --- Zeichnen (hinten nach vorn)
        let coat = Palette.coat
        let pointLegs = coat.pointLegs ? coat.point : nil
        let nearLeg = pointLegs ?? coat.fur
        let farLeg = pointLegs.map { $0.copy(alpha: 1)! } ?? coat.furShade
        drawLeg(ctx, legs[0], color: farLeg)
        drawLeg(ctx, legs[1], color: farLeg)
        if !tailInFront { drawTail(ctx, tail) }
        drawBody(ctx, center: bc, w: bw, h: bh, rot: bodyRot, standness: max(p.stand, p.curl), belly: p.belly)

        // Oberschenkel beim Sitzen
        let hf = (1 - p.stand) * (1 - p.curl) * (1 - p.held) * (1 - p.loaf) * (1 - p.belly)
        if hf > 0.02 {
            let hcen = lerp(bc, P(-15, 16), hf)
            drawHaunch(ctx, center: hcen, w: 30 * hf, h: 28 * hf)
        }

        if tailInFront { drawTail(ctx, tail) }
        drawLeg(ctx, legs[2], color: nearLeg)
        let pawOverHead = p.groom > 0.3
        if !pawOverHead { drawLeg(ctx, legs[3], color: nearLeg) }

        drawHead(ctx, center: hc, tilt: tilt, scale: headScale, pose: p, anim: a)
        if pawOverHead { drawLeg(ctx, legs[3], color: nearLeg) }

        ctx.restoreGState()
    }

    // MARK: Körperteile

    private static func drawLeg(_ ctx: CGContext, _ leg: (CGPoint, CGPoint), color: CGColor) {
        ctx.setLineCap(.round)
        ctx.setStrokeColor(Palette.outline)
        ctx.setLineWidth(13.4)
        ctx.strokeLineSegments(between: [leg.0, leg.1])
        ctx.setStrokeColor(color)
        ctx.setLineWidth(11)
        ctx.strokeLineSegments(between: [leg.0, leg.1])
        // Pfote mit weissem Söckchen
        let r = ellipseRect(P(leg.1.x + 1, leg.1.y), 13.5, 7.6)
        ctx.setFillColor(Palette.coat.sock)
        ctx.fillEllipse(in: r)
        ctx.setStrokeColor(Palette.outline)
        ctx.setLineWidth(1.2)
        ctx.strokeEllipse(in: r)
    }

    private static func tailPath(_ pts: [CGPoint], from t0: CGFloat = 0) -> CGPath {
        var q = pts
        if t0 > 0 { q = splitBezier(pts, at: t0) }
        let path = CGMutablePath()
        path.move(to: q[0])
        path.addCurve(to: q[3], control1: q[1], control2: q[2])
        return path
    }

    /// Rechter Teil einer kubischen Bézierkurve ab Parameter t (de Casteljau).
    private static func splitBezier(_ p: [CGPoint], at t: CGFloat) -> [CGPoint] {
        let p01 = lerp(p[0], p[1], t), p12 = lerp(p[1], p[2], t), p23 = lerp(p[2], p[3], t)
        let a = lerp(p01, p12, t), b = lerp(p12, p23, t)
        let m = lerp(a, b, t)
        return [m, b, p23, p[3]]
    }

    private static func drawTail(_ ctx: CGContext, _ pts: [CGPoint]) {
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.addPath(tailPath(pts)); let c = Palette.coat
        let fl: CGFloat = c.fluffy ? 1.45 : 1          // Langhaar: buschiger Schwanz
        ctx.setStrokeColor(Palette.outline); ctx.setLineWidth(9.9 * fl); ctx.strokePath()
        ctx.addPath(tailPath(pts)); ctx.setStrokeColor(c.tail ?? c.fur); ctx.setLineWidth(7.6 * fl); ctx.strokePath()
        if let stripe = c.stripe {
            ctx.setLineCap(.butt)
            ctx.addPath(tailPath(pts, from: 0.4)); ctx.setStrokeColor(stripe); ctx.setLineWidth(7.6)
            ctx.setLineDash(phase: 0, lengths: [3, 7]); ctx.strokePath(); ctx.setLineDash(phase: 0, lengths: [])
            ctx.setLineCap(.round)
            ctx.addPath(tailPath(pts, from: 0.86)); ctx.setStrokeColor(stripe); ctx.setLineWidth(7.6); ctx.strokePath()
        } else if c.point == nil, c.tail != nil {
            // dreifarbig: weisse Schwanzspitze
            ctx.addPath(tailPath(pts, from: 0.82)); ctx.setStrokeColor(c.fur); ctx.setLineWidth(7.6); ctx.strokePath()
        }
    }

    private static func drawBody(_ ctx: CGContext, center: CGPoint, w: CGFloat, h: CGFloat, rot: CGFloat, standness: CGFloat, belly: CGFloat) {
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: rot)
        let r = ellipseRect(.zero, w, h)
        ctx.setFillColor(Palette.fur)
        ctx.fillEllipse(in: r)

        ctx.saveGState()
        ctx.addEllipse(in: r)
        ctx.clip()
        // Brust (sitzen) bzw. Bauch (stehen) in Creme
        // … oder flauschiger Bauch oben, wenn sie auf dem Rücken liegt
        let chest = lerp(lerp(P(w * 0.26, -h * 0.08), P(w * 0.1, -h * 0.42), standness), P(w * 0.05, h * 0.3), belly)
        let cw = lerp(lerp(w * 0.42, w * 0.62, standness), w * 0.7, belly)
        let ch = lerp(lerp(h * 0.62, h * 0.38, standness), h * 0.6, belly)
        let coat = Palette.coat
        for pt in coat.patches where pt.part == .body {
            ctx.setFillColor(pt.color)
            ctx.fillEllipse(in: ellipseRect(P(pt.center.x * w, pt.center.y * h), pt.size.width * w, pt.size.height * h))
        }
        ctx.setFillColor(Palette.cream)
        ctx.fillEllipse(in: ellipseRect(chest, cw, ch))
        // Tigerstreifen auf dem Rücken
        if let stripe = coat.stripe, belly < 0.5 {
            ctx.setStrokeColor(stripe)
            ctx.setLineWidth(3.6)
            ctx.setLineCap(.round)
            for i in 0..<3 {
                let x = -w * 0.30 + CGFloat(i) * w * 0.17
                let top = P(x, h / 2 + 2)
                let bottom = P(x + 2.5, h / 2 - h * lerp(0.34, 0.42, standness))
                ctx.strokeLineSegments(between: [top, bottom])
            }
        }
        ctx.restoreGState()

        ctx.setStrokeColor(Palette.outline)
        ctx.setLineWidth(1.4)
        ctx.strokeEllipse(in: r)
        ctx.restoreGState()
    }

    private static func drawHaunch(_ ctx: CGContext, center: CGPoint, w: CGFloat, h: CGFloat) {
        let r = ellipseRect(center, w, h)
        ctx.setFillColor(Palette.fur)
        ctx.fillEllipse(in: r)
        ctx.saveGState()
        ctx.addEllipse(in: r); ctx.clip()
        for pt in Palette.coat.patches where pt.part == .haunch {
            ctx.setFillColor(pt.color)
            ctx.fillEllipse(in: ellipseRect(P(center.x + pt.center.x * w, center.y + pt.center.y * h), pt.size.width * w, pt.size.height * h))
        }
        if let stripe = Palette.coat.stripe {
            ctx.setStrokeColor(stripe)
            ctx.setLineWidth(3.2)
            ctx.setLineCap(.round)
            ctx.strokeLineSegments(between: [P(center.x - w * 0.15, center.y + h * 0.55), P(center.x - w * 0.05, center.y + h * 0.15)])
            ctx.strokeLineSegments(between: [P(center.x + w * 0.12, center.y + h * 0.55), P(center.x + w * 0.16, center.y + h * 0.2)])
        }
        ctx.restoreGState()
        ctx.setStrokeColor(Palette.outline)
        ctx.setLineWidth(1.5)
        ctx.strokeEllipse(in: r)
    }

    private static func earPath(left: Bool, inner: Bool) -> CGPath {
        let s: CGFloat = left ? -1 : 1
        let path = CGMutablePath()
        // runde Spitzen, etwas kleiner und weiter aussen
        if inner {
            path.move(to: P(s * 19, 10))
            path.addLine(to: P(s * 10.5, 15.5))
            path.addLine(to: P(s * 17.2, 22.5))
            path.addQuadCurve(to: P(s * 19.2, 21.5), control: P(s * 19, 24.5))
        } else {
            path.move(to: P(s * 23.5, 5))
            path.addLine(to: P(s * 6.5, 17))
            path.addLine(to: P(s * 17, 27))
            path.addQuadCurve(to: P(s * 21.8, 25.5), control: P(s * 21, 31))
        }
        path.closeSubpath()
        return path
    }

    private static func drawEar(_ ctx: CGContext, left: Bool, angle: CGFloat) {
        let s: CGFloat = left ? -1 : 1
        ctx.saveGState()
        ctx.translateBy(x: s * 13, y: 12)
        ctx.rotate(by: -s * angle)
        ctx.translateBy(x: -s * 13, y: -12)
        ctx.setLineJoin(.round)
        ctx.addPath(earPath(left: left, inner: false))
        ctx.setFillColor(Palette.coat.point ?? Palette.fur)
        ctx.setStrokeColor(Palette.outline)
        ctx.setLineWidth(2.6)
        ctx.drawPath(using: .fillStroke)
        ctx.addPath(earPath(left: left, inner: true))
        ctx.setFillColor(Palette.innerEar)
        ctx.setStrokeColor(Palette.innerEar)
        ctx.setLineWidth(2)
        ctx.drawPath(using: .fillStroke)
        ctx.restoreGState()
    }

    private static func drawHead(_ ctx: CGContext, center: CGPoint, tilt: CGFloat, scale: CGFloat, pose p: Pose, anim a: AnimState) {
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: tilt)
        ctx.scaleBy(x: scale, y: scale)

        // Halsband nur, wenn der Hals frei ist (nicht eingerollt, nicht im Napf)
        let neck = 1 - max(p.curl, p.eat, p.belly)
        if a.hat == .santa { drawScarf(ctx, time: a.time) } else if neck > 0.5 && a.collar != .none { drawCollar(ctx, a.collar, initial: a.initial, time: a.time) }

        let earFold = p.curl * 0.28 + p.held * 0.35 + p.headDrop * 0.12 + p.arch * 0.5
        drawEar(ctx, left: true, angle: a.earL + earFold)
        drawEar(ctx, left: false, angle: a.earR + earFold)

        let hw: CGFloat = 48, hh: CGFloat = 41
        let head = ellipseRect(.zero, hw, hh)
        let fx = lerp(0, 3.5, p.stand) * (1 - p.curl)

        // Langhaar: flauschige Wangenbüschel (hinter dem Kopfumriss)
        if Palette.coat.fluffy {
            let tufts = CGMutablePath()
            for sx in [CGFloat(-1), 1] {
                tufts.move(to: P(sx * 20, 2))
                tufts.addLine(to: P(sx * 29, -3))
                tufts.addLine(to: P(sx * 23, -6))
                tufts.addLine(to: P(sx * 30, -11))
                tufts.addLine(to: P(sx * 21, -12))
                tufts.addLine(to: P(sx * 25, -18))
                tufts.addLine(to: P(sx * 12, -16))
                tufts.closeSubpath()
            }
            ctx.addPath(tufts)
            ctx.setFillColor(Palette.fur)
            ctx.setStrokeColor(Palette.outline)
            ctx.setLineWidth(1.3)
            ctx.setLineJoin(.round)
            ctx.drawPath(using: .fillStroke)
        }

        ctx.setFillColor(Palette.fur)
        ctx.fillEllipse(in: head)

        let coat = Palette.coat
        ctx.saveGState()
        ctx.addEllipse(in: head); ctx.clip()
        for pt in coat.patches where pt.part == .head {
            ctx.setFillColor(pt.color)
            ctx.fillEllipse(in: ellipseRect(P(pt.center.x + fx * 0.5, pt.center.y), pt.size.width, pt.size.height))
        }
        if let pc = coat.point, coat.pointMask {
            // Siam-Maske
            ctx.setFillColor(pc.copy(alpha: 0.35)!)
            ctx.fillEllipse(in: ellipseRect(P(fx, -2), 40, 34))
            ctx.setFillColor(pc.copy(alpha: 0.6)!)
            ctx.fillEllipse(in: ellipseRect(P(fx, -6), 32, 24))
        }
        // Schnauze
        ctx.setFillColor(coat.muzzle)
        ctx.fillEllipse(in: ellipseRect(P(fx, -10), 25, 16))
        // Stirn- und Wangenstreifen
        if let stripe = coat.stripe {
            ctx.setStrokeColor(stripe)
            ctx.setLineCap(.round)
            ctx.setLineWidth(3)
            ctx.strokeLineSegments(between: [P(fx - 6.5, 22), P(fx - 4.8, 13.5), P(fx, 23), P(fx, 14.5), P(fx + 6.5, 22), P(fx + 4.8, 13.5)])
            ctx.setLineWidth(2.4)
            ctx.strokeLineSegments(between: [P(-25, 3), P(-18.5, 1), P(-25, -3.5), P(-19, -3.8), P(25, 3), P(18.5, 1), P(25, -3.5), P(19, -3.8)])
        }
        ctx.restoreGState()

        ctx.setStrokeColor(Palette.outline)
        ctx.setLineWidth(1.4)
        ctx.strokeEllipse(in: head)

        // Bäckchen
        ctx.setFillColor(Palette.blush)
        ctx.fillEllipse(in: ellipseRect(P(fx - 15.5, -6.5), 10, 5.4))
        ctx.fillEllipse(in: ellipseRect(P(fx + 15.5, -6.5), 10, 5.4))

        // Augen
        let open = clamp(p.eyeOpen * (1 - a.blink), 0, 1)
        for sx in [CGFloat(-1), 1] {
            var c = P(fx + sx * 10.6, 0.8)
            if open > 0.16 {
                let eh = 14.6 * open * (1 + 0.15 * p.arch)
                c.x += a.look.x * 1.5
                c.y += a.look.y * 1.1 - (1 - open) * 3
                let r = ellipseRect(c, 12.4, eh)
                ctx.setFillColor(Palette.eye)
                ctx.fillEllipse(in: r)
                ctx.saveGState()
                ctx.addEllipse(in: r); ctx.clip()
                if let iris = coat.iris {
                    ctx.setFillColor(iris)
                    ctx.fillEllipse(in: r.insetBy(dx: 0.9, dy: 0.9))
                    ctx.setFillColor(Palette.eye)
                    ctx.fillEllipse(in: ellipseRect(P(c.x + a.look.x * 0.6, c.y), 5.6, eh))
                }
                ctx.setFillColor(Palette.white)
                ctx.fillEllipse(in: ellipseRect(P(c.x + 2.2, c.y + eh * 0.2), 5.6, 5.6))
                ctx.fillEllipse(in: ellipseRect(P(c.x - 2.6, c.y - eh * 0.2), 2.6, 2.6))
                ctx.fillEllipse(in: ellipseRect(P(c.x + 3.4, c.y - eh * 0.26), 1.4, 1.4))
                ctx.restoreGState()
            } else {
                let path = CGMutablePath()
                if p.happy > 0.5 {
                    path.move(to: P(c.x - 4.6, c.y - 1.5))
                    path.addQuadCurve(to: P(c.x + 4.6, c.y - 1.5), control: P(c.x, c.y + 4.5))
                } else {
                    path.move(to: P(c.x - 4.6, c.y + 0.5))
                    path.addQuadCurve(to: P(c.x + 4.6, c.y + 0.5), control: P(c.x, c.y - 3.8))
                }
                ctx.addPath(path)
                ctx.setStrokeColor(coat.iris == nil ? Palette.eye : coat.outline.copy(alpha: 1)!)
                ctx.setLineWidth(1.9)
                ctx.setLineCap(.round)
                ctx.strokePath()
            }
        }

        // Gähnen
        if p.yawn > 0.04 {
            let mh = 11 * p.yawn
            let m = ellipseRect(P(fx, -10 - mh * 0.35), 6 + 3.5 * p.yawn, mh)
            ctx.setFillColor(Palette.mouthIn)
            ctx.fillEllipse(in: m)
            ctx.saveGState()
            ctx.addEllipse(in: m); ctx.clip()
            ctx.setFillColor(Palette.tongue)
            ctx.fillEllipse(in: ellipseRect(P(fx, m.minY + 1), m.width * 0.7, mh * 0.55))
            ctx.restoreGState()
        }

        // Blep: Zungenspitze vergessen
        if a.blep > 0.05 && p.yawn < 0.1 {
            ctx.setFillColor(Palette.tongue)
            ctx.fillEllipse(in: ellipseRect(P(fx + 0.6, -9.2 - 1.4 * a.blep), 3.8, 3.6 * a.blep + 0.4))
        }

        // Zunge beim Putzen
        if p.groom > 0.5 && sin(a.time * 7) > 0.1 {
            ctx.setFillColor(Palette.tongue)
            ctx.fillEllipse(in: ellipseRect(P(fx + 1, -9.6), 3.6, 3.2))
        }

        // Nase
        let nose = CGMutablePath()
        nose.move(to: P(fx - 2.8, -3.6))
        nose.addLine(to: P(fx + 2.8, -3.6))
        nose.addLine(to: P(fx, -6.4))
        nose.closeSubpath()
        ctx.addPath(nose)
        ctx.setFillColor(Palette.nose)
        ctx.setStrokeColor(Palette.nose)
        ctx.setLineWidth(1.4)
        ctx.setLineJoin(.round)
        ctx.drawPath(using: .fillStroke)

        // Mund ω
        let mouth = CGMutablePath()
        mouth.move(to: P(fx, -6.4))
        mouth.addQuadCurve(to: P(fx - 4.6, -7.4), control: P(fx - 1.4, -10.4))
        mouth.move(to: P(fx, -6.4))
        mouth.addQuadCurve(to: P(fx + 4.6, -7.4), control: P(fx + 1.4, -10.4))
        ctx.addPath(mouth)
        ctx.setStrokeColor(coat.mouth)
        ctx.setLineWidth(1.2)
        ctx.setLineCap(.round)
        ctx.strokePath()

        // Schnurrhaare
        ctx.setStrokeColor(Palette.whisker)
        ctx.setLineWidth(0.9)
        for sx in [CGFloat(-1), 1] {
            let o = P(fx + sx * 13, -7)
            ctx.strokeLineSegments(between: [o, P(fx + sx * 29, -3), o, P(fx + sx * 30, -8), o, P(fx + sx * 28, -12.5)])
        }

        if a.hat != .none { drawHat(ctx, a.hat, time: a.time, fx: fx) }

        ctx.restoreGState()
    }

    /// Feines Halsband unter dem Kinn: Schweizerfähnli, Glöggli, Mäscheli oder Namensschild.
    private static func drawCollar(_ ctx: CGContext, _ style: CollarStyle, initial: String, time t: CGFloat) {
        let colors: (CGColor, CGColor) = {
            switch style {
            case .bell: return (CGColor(red: 0.22, green: 0.45, blue: 0.82, alpha: 1), CGColor(red: 0.12, green: 0.25, blue: 0.50, alpha: 1))
            case .bow: return (CGColor(red: 1, green: 0.55, blue: 0.68, alpha: 1), CGColor(red: 0.62, green: 0.22, blue: 0.35, alpha: 1))
            case .tag: return (CGColor(red: 0.22, green: 0.58, blue: 0.42, alpha: 1), CGColor(red: 0.10, green: 0.34, blue: 0.24, alpha: 1))
            default: return (CGColor(red: 0.80, green: 0.16, blue: 0.18, alpha: 1), CGColor(red: 0.52, green: 0.10, blue: 0.12, alpha: 1))
            }
        }()
        let (red, line) = colors
        let band = CGMutablePath()
        band.move(to: P(-15, -17.8))
        band.addQuadCurve(to: P(15, -17.8), control: P(0, -23.8))
        ctx.setLineCap(.round)
        ctx.addPath(band); ctx.setStrokeColor(line); ctx.setLineWidth(3.6); ctx.strokePath()
        ctx.addPath(band); ctx.setStrokeColor(red); ctx.setLineWidth(2.4); ctx.strokePath()
        let gold = CGColor(red: 0.98, green: 0.78, blue: 0.25, alpha: 1)
        let goldLine = CGColor(red: 0.62, green: 0.44, blue: 0.10, alpha: 1)
        switch style {
        case .bell:
            ctx.saveGState()
            ctx.translateBy(x: 0, y: -21.5)
            ctx.rotate(by: sin(t * 3.1) * 0.12)
            let bell = ellipseRect(P(0, -4), 7.4, 7.4)
            ctx.setFillColor(gold); ctx.setStrokeColor(goldLine); ctx.setLineWidth(0.9)
            ctx.addEllipse(in: bell); ctx.drawPath(using: .fillStroke)
            ctx.strokeLineSegments(between: [P(-3.6, -4.6), P(3.6, -4.6), P(0, -4.6), P(0, -7.6)])
            ctx.setFillColor(CGColor(gray: 1, alpha: 0.7)); ctx.fillEllipse(in: ellipseRect(P(-1.3, -2.4), 1.8, 1.8))
            ctx.restoreGState()
            return
        case .bow:
            ctx.saveGState()
            ctx.translateBy(x: 0, y: -22.5)
            for sx in [CGFloat(-1), 1] {
                let loop = CGMutablePath()
                loop.move(to: .zero)
                loop.addCurve(to: P(sx * 8, -3), control1: P(sx * 2.5, 5), control2: P(sx * 9, 4))
                loop.addCurve(to: .zero, control1: P(sx * 7, -7), control2: P(sx * 2.5, -4))
                ctx.addPath(loop); ctx.setFillColor(red); ctx.setStrokeColor(line); ctx.setLineWidth(0.9)
                ctx.drawPath(using: .fillStroke)
            }
            ctx.addEllipse(in: ellipseRect(.zero, 3.6, 3.6)); ctx.drawPath(using: .fillStroke)
            ctx.restoreGState()
            return
        case .tag:
            let c = P(0, -25.6)
            ctx.setFillColor(gold); ctx.setStrokeColor(goldLine); ctx.setLineWidth(0.9)
            ctx.addEllipse(in: ellipseRect(c, 7.4, 7.4)); ctx.drawPath(using: .fillStroke)
            let font = NSFont.systemFont(ofSize: 5.2, weight: .heavy)
            let str = NSAttributedString(string: initial, attributes: [.font: font, .foregroundColor: NSColor(cgColor: goldLine) ?? .brown])
            let sz = str.size()
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
            str.draw(at: NSPoint(x: c.x - sz.width / 2, y: c.y - sz.height / 2 + 0.3))
            NSGraphicsContext.restoreGraphicsState()
            return
        default:
            break
        }
        let flag = CGPath(roundedRect: CGRect(x: -2.7, y: -27.4, width: 5.4, height: 5.4), cornerWidth: 0.8, cornerHeight: 0.8, transform: nil)
        ctx.addPath(flag); ctx.setFillColor(red); ctx.fillPath()
        ctx.setFillColor(CGColor(gray: 1, alpha: 1))
        let c = P(0, -24.7), k: CGFloat = 3.6
        ctx.fill(CGRect(x: c.x - k * 0.18, y: c.y - k * 0.5, width: k * 0.36, height: k))
        ctx.fill(CGRect(x: c.x - k * 0.5, y: c.y - k * 0.18, width: k, height: k * 0.36))
    }

    /// Roter Weihnachtsschal mit Schneeflöckchen (unter dem Kinn)
    private static func drawScarf(_ ctx: CGContext, time t: CGFloat) {
        let red = CGColor(red: 0.84, green: 0.18, blue: 0.20, alpha: 1)
        let line = CGColor(red: 0.45, green: 0.10, blue: 0.12, alpha: 1)
        ctx.setLineJoin(.round)
        // herabhängendes Ende
        ctx.saveGState()
        ctx.translateBy(x: 8, y: -24)
        ctx.rotate(by: -0.15 + sin(t * 1.4) * 0.05)
        let end = CGPath(roundedRect: CGRect(x: -5, y: -17, width: 10, height: 18), cornerWidth: 3, cornerHeight: 3, transform: nil)
        ctx.addPath(end); ctx.setFillColor(red); ctx.setStrokeColor(line); ctx.setLineWidth(1.3)
        ctx.drawPath(using: .fillStroke)
        ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.9)); ctx.setLineWidth(1.6)
        ctx.strokeLineSegments(between: [P(-5, -13), P(5, -13), P(-5, -9.5), P(5, -9.5)])
        ctx.restoreGState()
        // Band um den Hals
        let band = CGPath(roundedRect: CGRect(x: -21, y: -27, width: 42, height: 11), cornerWidth: 5.5, cornerHeight: 5.5, transform: nil)
        ctx.addPath(band); ctx.setFillColor(red); ctx.setStrokeColor(line); ctx.setLineWidth(1.3)
        ctx.drawPath(using: .fillStroke)
        ctx.setFillColor(CGColor(gray: 1, alpha: 0.95))
        for x in [CGFloat(-13), -3, 7, 16] {
            ctx.fillEllipse(in: ellipseRect(P(x, -21.5), 2.6, 2.6))
        }
    }

    /// Mütze im Kopf-Koordinatensystem (Kopf = Ellipse 48×41 um den Ursprung).
    private static func drawHat(_ ctx: CGContext, _ hat: Hat, time t: CGFloat, fx: CGFloat = 0) {
        let line = CGColor(red: 0.35, green: 0.12, blue: 0.14, alpha: 1)
        ctx.setLineJoin(.round)
        ctx.setLineCap(.round)
        switch hat {
        case .none: return
        case .santa:
            let red = CGColor(red: 0.86, green: 0.18, blue: 0.20, alpha: 1)
            let fur = CGColor(red: 1, green: 0.99, blue: 0.97, alpha: 1)
            let swing = sin(t * 1.6) * 1.5
            let cone = CGMutablePath()
            cone.move(to: P(-15, 15))
            cone.addCurve(to: P(19 + swing, 33), control1: P(-10, 36), control2: P(6, 44))
            cone.addCurve(to: P(15, 15), control1: P(14, 30), control2: P(14, 22))
            cone.closeSubpath()
            ctx.addPath(cone)
            ctx.setFillColor(red)
            ctx.setStrokeColor(line)
            ctx.setLineWidth(1.4)
            ctx.drawPath(using: .fillStroke)
            let band = CGRect(x: -18, y: 11, width: 36, height: 8)
            ctx.addPath(CGPath(roundedRect: band, cornerWidth: 4, cornerHeight: 4, transform: nil))
            ctx.setFillColor(fur)
            ctx.drawPath(using: .fillStroke)
            ctx.addEllipse(in: ellipseRect(P(20 + swing, 31), 8, 8))
            ctx.drawPath(using: .fillStroke)
        case .party:
            let cone = CGMutablePath()
            cone.move(to: P(-9, 16))
            cone.addLine(to: P(2, 42))
            cone.addLine(to: P(11, 16))
            cone.closeSubpath()
            ctx.saveGState()
            ctx.translateBy(x: 0, y: 0)
            ctx.rotate(by: -0.12)
            ctx.addPath(cone)
            ctx.setFillColor(CGColor(red: 0.45, green: 0.62, blue: 0.98, alpha: 1))
            ctx.fillPath()
            ctx.saveGState()
            ctx.addPath(cone); ctx.clip()
            ctx.setStrokeColor(CGColor(red: 1, green: 0.85, blue: 0.3, alpha: 1))
            ctx.setLineWidth(3)
            for y in stride(from: CGFloat(18), to: 44, by: 8) {
                ctx.strokeLineSegments(between: [P(-14, y), P(16, y + 6)])
            }
            ctx.restoreGState()
            ctx.addPath(cone)
            ctx.setStrokeColor(CGColor(red: 0.18, green: 0.25, blue: 0.50, alpha: 1))
            ctx.setLineWidth(1.3)
            ctx.strokePath()
            ctx.setFillColor(CGColor(red: 1, green: 0.45, blue: 0.55, alpha: 1))
            ctx.fillEllipse(in: ellipseRect(P(2, 43), 7, 7))
            ctx.restoreGState()
        case .bunny:
            // Haarreif mit langen Hasenohren, eins leicht geknickt
            let white = CGColor(red: 0.99, green: 0.98, blue: 0.96, alpha: 1)
            let pink = CGColor(red: 1, green: 0.72, blue: 0.78, alpha: 1)
            let grey = CGColor(red: 0.45, green: 0.40, blue: 0.42, alpha: 1)
            let band = CGMutablePath()
            band.move(to: P(-17, 14)); band.addQuadCurve(to: P(17, 14), control: P(0, 27))
            ctx.addPath(band); ctx.setStrokeColor(CGColor(red: 0.95, green: 0.55, blue: 0.68, alpha: 1)); ctx.setLineWidth(3); ctx.strokePath()
            for (k, sx) in [CGFloat(-1), 1].enumerated() {
                ctx.saveGState()
                ctx.translateBy(x: sx * 6, y: 19)
                ctx.rotate(by: -sx * 0.22 + (k == 1 ? sin(t * 1.3) * 0.04 : 0))
                let ear = ellipseRect(P(0, 15), 10, 30)
                ctx.setFillColor(white); ctx.setStrokeColor(grey); ctx.setLineWidth(1.3)
                ctx.addEllipse(in: ear); ctx.drawPath(using: .fillStroke)
                ctx.setFillColor(pink); ctx.fillEllipse(in: ellipseRect(P(0, 15), 5, 22))
                ctx.restoreGState()
            }
        case .witch:
            let hat = CGColor(red: 0.30, green: 0.20, blue: 0.42, alpha: 1)
            let dark = CGColor(red: 0.14, green: 0.09, blue: 0.20, alpha: 1)
            ctx.saveGState()
            ctx.rotate(by: 0.12)
            let brim = ellipseRect(P(0, 17), 50, 9)
            ctx.addEllipse(in: brim); ctx.setFillColor(hat); ctx.setStrokeColor(dark); ctx.setLineWidth(1.3); ctx.drawPath(using: .fillStroke)
            let cone = CGMutablePath()
            cone.move(to: P(-13, 18)); cone.addCurve(to: P(9, 50), control1: P(-9, 34), control2: P(-2, 44))
            cone.addQuadCurve(to: P(17, 45 + sin(t * 1.5)), control: P(14, 50))
            cone.addCurve(to: P(13, 18), control1: P(10, 40), control2: P(12, 28))
            cone.closeSubpath()
            ctx.addPath(cone); ctx.setFillColor(hat); ctx.drawPath(using: .fillStroke)
            ctx.setFillColor(CGColor(red: 1.0, green: 0.58, blue: 0.16, alpha: 1))
            ctx.fill(CGRect(x: -12.5, y: 19, width: 25.5, height: 4.5))
            ctx.setFillColor(CGColor(red: 1, green: 0.88, blue: 0.35, alpha: 1))
            ctx.fill(CGRect(x: -2.5, y: 18.6, width: 5, height: 5.3))
            ctx.restoreGState()
        case .flag:
            // Fähnli hinter dem rechten Ohr, flattert leicht
            ctx.setStrokeColor(CGColor(red: 0.50, green: 0.36, blue: 0.22, alpha: 1)); ctx.setLineWidth(1.6)
            ctx.strokeLineSegments(between: [P(21, 22), P(25, 44)])
            ctx.saveGState()
            ctx.translateBy(x: 25, y: 44)
            ctx.rotate(by: -0.25 + sin(t * 2.2) * 0.06)
            let red = CGColor(red: 0.85, green: 0.12, blue: 0.15, alpha: 1)
            ctx.setFillColor(red); ctx.fill(CGRect(x: 0, y: -12, width: 13, height: 12))
            ctx.setFillColor(CGColor(gray: 1, alpha: 1))
            ctx.fill(CGRect(x: 5.2, y: -9.8, width: 2.6, height: 7.6))
            ctx.fill(CGRect(x: 2.7, y: -7.3, width: 7.6, height: 2.6))
            ctx.restoreGState()
        case .mask:
            // Fasnachts-Augenmaske mit Löchern für die Augen und einer Feder
            let path = CGMutablePath()
            path.move(to: P(fx - 25, 2)); path.addCurve(to: P(fx, 7), control1: P(fx - 22, 13), control2: P(fx - 8, 12))
            path.addCurve(to: P(fx + 25, 2), control1: P(fx + 8, 12), control2: P(fx + 22, 13))
            path.addCurve(to: P(fx, -6), control1: P(fx + 22, -9), control2: P(fx + 7, -8))
            path.addCurve(to: P(fx - 25, 2), control1: P(fx - 7, -8), control2: P(fx - 22, -9))
            path.addEllipse(in: ellipseRect(P(fx - 10.6, 0.8), 14, 13))
            path.addEllipse(in: ellipseRect(P(fx + 10.6, 0.8), 14, 13))
            ctx.addPath(path)
            ctx.setFillColor(CGColor(red: 0.42, green: 0.22, blue: 0.70, alpha: 1))
            ctx.fillPath(using: .evenOdd)
            ctx.addPath(path); ctx.setStrokeColor(CGColor(red: 0.98, green: 0.80, blue: 0.25, alpha: 1)); ctx.setLineWidth(1.3); ctx.strokePath()
            ctx.saveGState()
            ctx.translateBy(x: fx - 22, y: 6)
            ctx.rotate(by: 0.5 + sin(t * 2) * 0.08)
            ctx.setFillColor(CGColor(red: 0.20, green: 0.72, blue: 0.62, alpha: 1))
            ctx.fillEllipse(in: ellipseRect(P(0, 9), 5, 18))
            ctx.restoreGState()
        case .bow:
            // rosa Mäscheli am linken Ohr
            ctx.saveGState()
            ctx.translateBy(x: -14, y: 19)
            ctx.rotate(by: 0.35)
            let pink = CGColor(red: 1, green: 0.50, blue: 0.64, alpha: 1)
            let line = CGColor(red: 0.62, green: 0.20, blue: 0.32, alpha: 1)
            for sx in [CGFloat(-1), 1] {
                let loop = CGMutablePath()
                loop.move(to: .zero)
                loop.addCurve(to: P(sx * 10, -5), control1: P(sx * 3, 6), control2: P(sx * 11, 5))
                loop.addCurve(to: .zero, control1: P(sx * 9, -9), control2: P(sx * 3, -5))
                ctx.addPath(loop); ctx.setFillColor(pink); ctx.setStrokeColor(line); ctx.setLineWidth(1.1)
                ctx.drawPath(using: .fillStroke)
            }
            ctx.addEllipse(in: ellipseRect(.zero, 4.6, 4.6)); ctx.drawPath(using: .fillStroke)
            ctx.restoreGState()
        }
    }

    // MARK: Effekte

    static func drawHeart(_ ctx: CGContext, at c: CGPoint, size s: CGFloat, alpha: CGFloat) {
        ctx.setFillColor(CGColor(red: 1, green: 0.42, blue: 0.52, alpha: alpha))
        ctx.fillEllipse(in: ellipseRect(P(c.x - s * 0.25, c.y + s * 0.1), s * 0.56, s * 0.56))
        ctx.fillEllipse(in: ellipseRect(P(c.x + s * 0.25, c.y + s * 0.1), s * 0.56, s * 0.56))
        let tri = CGMutablePath()
        tri.move(to: P(c.x - s * 0.52, c.y + s * 0.02))
        tri.addLine(to: P(c.x + s * 0.52, c.y + s * 0.02))
        tri.addLine(to: P(c.x, c.y - s * 0.58))
        tri.closeSubpath()
        ctx.addPath(tri)
        ctx.fillPath()
    }

    private static let zFont: NSFont = {
        let base = NSFont.systemFont(ofSize: 13, weight: .heavy)
        if let d = base.fontDescriptor.withDesign(.rounded) { return NSFont(descriptor: d, size: 13) ?? base }
        return base
    }()

    /// Schneeflocke: sechs Arme mit kleinen Ästchen
    static func drawSnowflake(_ ctx: CGContext, at c: CGPoint, size s: CGFloat, angle: CGFloat, alpha: CGFloat) {
        ctx.saveGState()
        ctx.translateBy(x: c.x, y: c.y)
        ctx.rotate(by: angle)
        ctx.setStrokeColor(CGColor(red: 0.62, green: 0.80, blue: 0.98, alpha: alpha))
        ctx.setLineWidth(max(0.9, s * 0.13))
        ctx.setLineCap(.round)
        let r = s / 2
        for k in 0..<6 {
            ctx.saveGState()
            ctx.rotate(by: CGFloat(k) * .pi / 3)
            ctx.strokeLineSegments(between: [.zero, P(0, r), P(0, r * 0.55), P(-r * 0.28, r * 0.8), P(0, r * 0.55), P(r * 0.28, r * 0.8)])
            ctx.restoreGState()
        }
        ctx.restoreGState()
    }

    /// Herbstblatt, das im Wind trudelt
    static func drawLeaf(_ ctx: CGContext, at c: CGPoint, time t: CGFloat, alpha: CGFloat) {
        ctx.saveGState()
        ctx.translateBy(x: c.x, y: c.y)
        ctx.rotate(by: sin(t * 2.3) * 0.8)
        ctx.scaleBy(x: 0.35 + 0.65 * abs(cos(t * 1.7)), y: 1)
        let leaf = CGMutablePath()
        leaf.move(to: P(-8, 0)); leaf.addQuadCurve(to: P(8, 1), control: P(0, 9)); leaf.addQuadCurve(to: P(-8, 0), control: P(0, -7))
        ctx.addPath(leaf)
        ctx.setFillColor(CGColor(red: 0.90, green: 0.45, blue: 0.18, alpha: alpha))
        ctx.setStrokeColor(CGColor(red: 0.55, green: 0.25, blue: 0.10, alpha: alpha))
        ctx.setLineWidth(1)
        ctx.drawPath(using: .fillStroke)
        ctx.strokeLineSegments(between: [P(-10, -0.5), P(7, 1)])
        ctx.restoreGState()
    }

    /// Was Büsi jagt, je nach Jahreszeit: Schmetterling, Herbstblatt oder Schneeflocke.
    static func drawVisitor(_ ctx: CGContext, season: Season, at c: CGPoint, time t: CGFloat, alpha: CGFloat) {
        switch season {
        case .autumn: drawLeaf(ctx, at: c, time: t, alpha: alpha)
        case .winter: drawSnowflake(ctx, at: c, size: 11, angle: t * 0.9, alpha: alpha)
        default: drawButterfly(ctx, at: c, time: t, alpha: alpha)
        }
    }

    /// Ein kleiner (imaginärer?) Schmetterling.
    static func drawButterfly(_ ctx: CGContext, at c: CGPoint, time t: CGFloat, alpha: CGFloat) {
        let flap = 0.25 + 0.75 * abs(sin(t * 13))
        ctx.saveGState()
        ctx.translateBy(x: c.x, y: c.y)
        ctx.rotate(by: sin(t * 3) * 0.2)
        let wing = CGColor(red: 0.55, green: 0.72, blue: 1.0, alpha: alpha)
        let wing2 = CGColor(red: 0.98, green: 0.80, blue: 0.40, alpha: alpha)
        let line = CGColor(red: 0.25, green: 0.25, blue: 0.45, alpha: alpha)
        for s in [CGFloat(-1), 1] {
            ctx.setFillColor(wing)
            ctx.fillEllipse(in: ellipseRect(P(s * 3.6 * flap, 2.2), 7.4 * flap, 7))
            ctx.setFillColor(wing2)
            ctx.fillEllipse(in: ellipseRect(P(s * 2.6 * flap, -2.6), 5 * flap, 4.6))
        }
        ctx.setStrokeColor(line)
        ctx.setLineWidth(1.4)
        ctx.setLineCap(.round)
        ctx.strokeLineSegments(between: [P(0, -4), P(0, 4.5), P(0, 4.5), P(-2, 7.5), P(0, 4.5), P(2, 7.5)])
        ctx.restoreGState()
    }

    /// Sprechblase (z. B. „Miau!“) oder schwebender Text („prrr“).
    static func drawText(_ ctx: CGContext, _ text: String, at c: CGPoint, size s: CGFloat, alpha: CGFloat, bubble: Bool) {
        let font = NSFont(descriptor: zFont.fontDescriptor, size: s) ?? zFont
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor(cgColor: Palette.ink.copy(alpha: alpha)!) ?? .brown,
        ]
        let str = NSString(string: text)
        let size = str.size(withAttributes: attrs)
        if bubble {
            let r = CGRect(x: c.x - size.width / 2 - 6, y: c.y - size.height / 2 - 3, width: size.width + 12, height: size.height + 6)
            let path = CGMutablePath()
            path.addRoundedRect(in: r, cornerWidth: r.height / 2, cornerHeight: r.height / 2)
            path.move(to: P(r.midX - 9, r.minY + 0.5))
            path.addLine(to: P(r.midX - 13, r.minY - 6))
            path.addLine(to: P(r.midX - 3, r.minY + 0.5))
            ctx.addPath(path)
            ctx.setFillColor(Palette.white.copy(alpha: alpha * 0.95)!)
            ctx.fillPath()
            ctx.addPath(CGPath(roundedRect: r, cornerWidth: r.height / 2, cornerHeight: r.height / 2, transform: nil))
            ctx.setStrokeColor(Palette.ink.copy(alpha: alpha * 0.8)!)
            ctx.setLineWidth(1.2)
            ctx.strokePath()
        }
        str.draw(at: NSPoint(x: c.x - size.width / 2, y: c.y - size.height / 2), withAttributes: attrs)
    }

    static func drawZ(_ ctx: CGContext, at c: CGPoint, size s: CGFloat, alpha: CGFloat) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont(descriptor: zFont.fontDescriptor, size: s) ?? zFont,
            .foregroundColor: NSColor(cgColor: Palette.ink.copy(alpha: alpha)!) ?? .brown,
        ]
        NSString(string: "z").draw(at: NSPoint(x: c.x - s * 0.3, y: c.y - s * 0.5), withAttributes: attrs)
    }
}
