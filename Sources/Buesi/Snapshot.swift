import AppKit

/// Entwickler-Hilfe: `Buesi --snapshot <ordner>` rendert die Grundposen als PNG.
enum Snapshot {
    static func renderAll(to dir: String) {
        // BUESI_TRANSPARENT=1: ohne Hintergrund (für die Landing Page)
        let clear = ProcessInfo.processInfo.environment["BUESI_TRANSPARENT"] != nil
        NSApplication.shared.appearance = NSAppearance(named: .aqua)
        let cat = Cat()
        if let st = Persistence.load() { cat.apply(st) }
        cat.remember(.favoriteToy, text: "Das erste Lieblingsspielzeug: Wollknäuel")
        try? AboutWindow(cat: cat).image()?.representation(using: .png, properties: [:])?
            .write(to: URL(fileURLWithPath: dir).appendingPathComponent("about.png"))
        var sit = Pose()
        sit.headTilt = 0.1
        var walk = Pose(); walk.stand = 1; walk.tailEnergy = 0.5
        var sleep = Pose(); sleep.curl = 1; sleep.eyeOpen = 0; sleep.tailEnergy = 0.1
        var yawn = Pose(); yawn.yawn = 1; yawn.eyeOpen = 0.05
        var stretch = Pose(); stretch.stand = 1; stretch.stretch = 1; stretch.eyeOpen = 0.55
        var happy = Pose(); happy.happy = 1; happy.eyeOpen = 0; happy.headTilt = 0.16
        var held = Pose(); held.held = 1
        var doze = Pose(); doze.eyeOpen = 0.3; doze.headDrop = 1
        var walkAnim = AnimState(); walkAnim.gait = 1; walkAnim.walkPhase = 0.9
        var eat = Pose(); eat.stand = 1; eat.eat = 1; eat.eyeOpen = 0; eat.happy = 1
        var bat = Pose(); bat.stand = 0.35; bat.paw = 1; bat.tailEnergy = 0.9
        var meow = Pose(); meow.yawn = 0.4; meow.headTilt = 0.12
        var groom = Pose(); groom.groom = 1; groom.eyeOpen = 0
        var startle = Pose(); startle.stand = 1; startle.arch = 1
        var lounge = Pose(); lounge.curl = 0.82; lounge.eyeOpen = 0.6
        var pounce = Pose(); pounce.stand = 1; pounce.paw = 1
        var hopAnim = AnimState(); hopAnim.hop = 30
        var knead = Pose(); knead.stand = 0.35; knead.knead = 1; knead.eyeOpen = 0; knead.happy = 1
        var belly = Pose(); belly.curl = 1; belly.belly = 1; belly.eyeOpen = 0; belly.tailEnergy = 0.1
        var loaf = Pose(); loaf.loaf = 1; loaf.eyeOpen = 0.75
        var hook = Pose(); hook.stand = 1; hook.tailHook = 1; hook.tailEnergy = 0.6; hook.headTilt = 0.1
        var blepAnim = AnimState(); blepAnim.blep = 1
        var kneadAnim = AnimState(); kneadAnim.time = 0.26
        // Für die Landing Page: Überraschungen und Accessoires
        func sheet(_ name: String, units: CGSize, _ draw: (CGContext) -> Void) {
            let k: CGFloat = 3
            guard let c = CGContext(data: nil, width: Int(units.width * k), height: Int(units.height * k), bitsPerComponent: 8, bytesPerRow: 0,
                                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            if !clear { c.setFillColor(CGColor(red: 0.88, green: 0.90, blue: 0.95, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: units.width * k, height: units.height * k)) }
            NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
            c.scaleBy(x: k, y: k)
            draw(c)
            if let img = c.makeImage() {
                try? NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])?
                    .write(to: URL(fileURLWithPath: dir).appendingPathComponent(name))
            }
        }
        sheet("surprises.png", units: CGSize(width: 1180, height: 175)) { c in
            var lift3 = AnimState(); lift3.groundLift = 3
            var lift7 = AnimState(); lift7.groundLift = 7
            var tail = Pose(); tail.tailEnergy = 0.3
            let scenes: [(CGFloat, (CGContext) -> Void)] = [
                (70, { c in ItemRenderer.drawBox(c, front: false, back: true); CatRenderer.draw(c, pose: lounge, anim: lift3); ItemRenderer.drawBox(c, front: true, back: false) }),
                (225, { c in ItemRenderer.drawBag(c, front: false, back: true); CatRenderer.draw(c, pose: tail, anim: lift3); ItemRenderer.drawBag(c, front: true, back: false) }),
                (380, { c in ItemRenderer.drawCushion(c, variant: 1); CatRenderer.draw(c, pose: sleep, anim: lift7) }),
                (535, { c in ItemRenderer.drawTree(c, variant: 0); c.translateBy(x: 0, y: DesktopItem.treeTop); CatRenderer.draw(c, pose: loaf, anim: AnimState()) }),
                (690, { c in ItemRenderer.drawSunbeam(c); CatRenderer.draw(c, pose: lounge, anim: AnimState()) }),
                (850, { c in ItemRenderer.drawPumpkin(c, front: false, back: true); CatRenderer.draw(c, pose: tail, anim: lift3); ItemRenderer.drawPumpkin(c, front: true, back: false) }),
                (1020, { c in ItemRenderer.drawFir(c); c.translateBy(x: 6, y: 0); CatRenderer.draw(c, pose: sleep, anim: AnimState()) }),
            ]
            for (x, d) in scenes { c.saveGState(); c.translateBy(x: x, y: 10); d(c); c.restoreGState() }
        }
        sheet("accessories.png", units: CGSize(width: 1180, height: 150)) { c in
            let looks: [(Hat, CollarStyle)] = [(.none, .swiss), (.none, .bell), (.none, .bow), (.none, .tag), (.santa, .none),
                                               (.party, .none), (.mask, .none), (.bow, .none), (.bunny, .none), (.flag, .swiss), (.witch, .none)]
            for (k, (h, col)) in looks.enumerated() {
                var an = AnimState(); an.hat = h; an.collar = col; an.initial = "B"; an.time = 0.4
                var po = Pose(); po.headTilt = k % 2 == 0 ? 0.08 : -0.06; po.tailEnergy = 0.3
                c.saveGState(); c.translateBy(x: 60 + CGFloat(k) * 106, y: 8); c.scaleBy(x: 0.92, y: 0.92)
                CatRenderer.draw(c, pose: po, anim: an)
                c.restoreGState()
            }
        }
        // Hüte & Feiertage
        if let hctx = CGContext(data: nil, width: 8 * 150 * 3, height: 130 * 3, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
            if !clear { hctx.setFillColor(CGColor(red: 0.88, green: 0.90, blue: 0.95, alpha: 1)); hctx.fill(CGRect(x: 0, y: 0, width: 3600, height: 390)) }
            hctx.scaleBy(x: 3, y: 3)
            let hats: [Hat] = [.santa, .party, .bunny, .witch, .flag, .mask, .bow, .none]
            for (k, h) in hats.enumerated() {
                var an = AnimState(); an.hat = h; an.time = 0.4
                var po = Pose(); po.headTilt = 0.08
                hctx.saveGState(); hctx.translateBy(x: 75 + CGFloat(k) * 150, y: 10)
                CatRenderer.draw(hctx, pose: po, anim: an)
                hctx.restoreGState()
            }
            if let img = hctx.makeImage() {
                try? NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])?
                    .write(to: URL(fileURLWithPath: dir).appendingPathComponent("hats.png"))
            }
        }
        // Halsbänder, Saison-Möbel, Besucher & Osterei
        if let xctx = CGContext(data: nil, width: 9 * 150 * 3, height: 2 * 140 * 3, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
            if !clear { xctx.setFillColor(CGColor(red: 0.88, green: 0.90, blue: 0.95, alpha: 1)); xctx.fill(CGRect(x: 0, y: 0, width: 9 * 450, height: 840)) }
            NSGraphicsContext.current = NSGraphicsContext(cgContext: xctx, flipped: false)
            xctx.scaleBy(x: 3, y: 3)
            for (k, c) in CollarStyle.allCases.enumerated() {
                var an = AnimState(); an.collar = c; an.initial = "M"
                xctx.saveGState(); xctx.translateBy(x: 75 + CGFloat(k) * 150, y: 150); CatRenderer.draw(xctx, pose: Pose(), anim: an); xctx.restoreGState()
            }
            for (k, d) in [{ (c: CGContext) in CatRenderer.drawButterfly(c, at: P(0, 40), time: 0.1, alpha: 1) },
                           { c in CatRenderer.drawLeaf(c, at: P(0, 40), time: 0.3, alpha: 1) },
                           { c in CatRenderer.drawSnowflake(c, at: P(0, 40), size: 11, angle: 0.2, alpha: 1) },
                           { c in ItemRenderer.drawGift(c, variant: 3) }].enumerated() {
                xctx.saveGState(); xctx.translateBy(x: 780 + CGFloat(k) * 40, y: 160); xctx.scaleBy(x: 1.5, y: 1.5); d(xctx); xctx.restoreGState()
            }
            var lift3 = AnimState(); lift3.groundLift = 3
            let scenes: [(CGContext) -> Void] = [
                { c in ItemRenderer.drawPumpkin(c, front: false, back: true); CatRenderer.draw(c, pose: sit, anim: lift3); ItemRenderer.drawPumpkin(c, front: true, back: false) },
                { c in ItemRenderer.drawFir(c); c.translateBy(x: 6, y: 0); CatRenderer.draw(c, pose: sleep, anim: AnimState()) },
                { c in ItemRenderer.drawSunbeam(c); CatRenderer.draw(c, pose: lounge, anim: AnimState()) },
                { c in ItemRenderer.drawPumpkin(c, front: true, back: true) },
                { c in ItemRenderer.drawFir(c) },
                { c in ItemRenderer.drawSunbeam(c) },
            ]
            for (k, d) in scenes.enumerated() {
                xctx.saveGState(); xctx.translateBy(x: 90 + CGFloat(k) * 170, y: 8); d(xctx); xctx.restoreGState()
            }
            if let img = xctx.makeImage() {
                try? NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])?
                    .write(to: URL(fileURLWithPath: dir).appendingPathComponent("extras.png"))
            }
        }
        // Überraschungs-Möbel mit Büsi
        if let fctx = CGContext(data: nil, width: 5 * 200 * 3, height: 175 * 3, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
            if !clear { fctx.setFillColor(CGColor(red: 0.88, green: 0.90, blue: 0.95, alpha: 1)); fctx.fill(CGRect(x: 0, y: 0, width: 3000, height: 525)) }
            NSGraphicsContext.current = NSGraphicsContext(cgContext: fctx, flipped: false)
            fctx.scaleBy(x: 3, y: 3)
            var lift3 = AnimState(); lift3.groundLift = 3
            var lift7 = AnimState(); lift7.groundLift = 7
            var scratch = Pose(); scratch.stand = 0.35; scratch.paw = 1; scratch.eyeOpen = 0.7; scratch.tailEnergy = 0.6
            var scratchAnim = AnimState(); scratchAnim.time = 0.26
            let scenes: [(CGContext) -> Void] = [
                { c in ItemRenderer.drawBox(c, front: false, back: true); CatRenderer.draw(c, pose: lounge, anim: lift3); ItemRenderer.drawBox(c, front: true, back: false) },
                { c in ItemRenderer.drawBag(c, front: false, back: true); CatRenderer.draw(c, pose: sit, anim: lift3); ItemRenderer.drawBag(c, front: true, back: false) },
                { c in ItemRenderer.drawCushion(c, variant: 1); CatRenderer.draw(c, pose: sleep, anim: lift7) },
                { c in ItemRenderer.drawTree(c, variant: 0); c.translateBy(x: 0, y: DesktopItem.treeTop); CatRenderer.draw(c, pose: lounge, anim: AnimState()) },
                { c in ItemRenderer.drawTree(c, variant: 2); c.translateBy(x: -30, y: 0); CatRenderer.draw(c, pose: scratch, anim: scratchAnim) },
            ]
            for (k, d) in scenes.enumerated() {
                fctx.saveGState(); fctx.translateBy(x: 100 + CGFloat(k) * 200, y: 12); d(fctx); fctx.restoreGState()
            }
            if let img = fctx.makeImage() {
                try? NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])?
                    .write(to: URL(fileURLWithPath: dir).appendingPathComponent("furniture.png"))
            }
        }
        // Alle Fellvarianten (und Weihnachten) nebeneinander
        let looks: [(CoatVariant, Hat)] = CoatVariant.allCases.map { ($0, .none) } + [(.ragdoll, .santa)]
        if let cctx = CGContext(data: nil, width: 5 * 330, height: 2 * 300, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
            if !clear { cctx.setFillColor(CGColor(red: 0.93, green: 0.92, blue: 0.90, alpha: 1)); cctx.fill(CGRect(x: 0, y: 0, width: 5 * 330, height: 600)) }
            let saved = Palette.coat
            for (k, (v, h)) in looks.enumerated() {
                Palette.coat = v.coat
                var sitPose = Pose(); sitPose.tailEnergy = 0.3
                var an = AnimState(); an.hat = h; an.time = 0.4
                cctx.saveGState()
                cctx.translateBy(x: CGFloat(k % 5) * 330 + 150, y: CGFloat(1 - k / 5) * 300 + 30)
                cctx.scaleBy(x: 2.4, y: 2.4)
                CatRenderer.draw(cctx, pose: sitPose, anim: an)
                cctx.restoreGState()
            }
            Palette.coat = saved
            if let img = cctx.makeImage() {
                try? NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])?
                    .write(to: URL(fileURLWithPath: dir).appendingPathComponent("coats.png"))
            }
        }

        // Alle Spielzeuge nebeneinander
        if let tctx = CGContext(data: nil, width: 1800, height: 480, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
            if !clear { tctx.setFillColor(CGColor(red: 0.88, green: 0.90, blue: 0.95, alpha: 1)); tctx.fill(CGRect(x: 0, y: 0, width: 1800, height: 480)) }
            tctx.scaleBy(x: 3, y: 3)
            let draws: [(CGContext) -> Void] = [
                { ItemRenderer.drawYarn($0, angle: 0.3, variant: 1) }, { ItemRenderer.drawToyMouse($0, angle: 0) },
                { ItemRenderer.drawBall($0, angle: 0.5, variant: 0) }, { ItemRenderer.drawPaper($0, angle: 0.2) },
                { ItemRenderer.drawFish($0, angle: 0.1, variant: 2) }, { ItemRenderer.drawSpring($0, squash: 0, variant: 0) },
                { ItemRenderer.drawFeather($0, angle: 0, variant: 0) }, { ItemRenderer.drawCork($0, angle: 0) },
                { ItemRenderer.drawHairTie($0, angle: 0, variant: 0) }, { ItemRenderer.drawCap($0, angle: 0) },
                { ItemRenderer.drawCatnip($0, angle: 0) }, { ItemRenderer.drawPingpong($0, angle: 0, variant: 0) },
                { ItemRenderer.drawStrawberry($0, angle: 0) }, { ItemRenderer.drawPompom($0, angle: 0, variant: 0) },
                { ItemRenderer.drawDice($0, angle: 0) }, { ItemRenderer.drawChestnut($0, angle: 0) },
                { ItemRenderer.drawWand($0, top: P(0, 64), sway: 0.3) }, { CatRenderer.drawButterfly($0, at: P(0, 30), time: 0.1, alpha: 1) },
            ]
            for (k, d) in draws.enumerated() {
                tctx.saveGState(); tctx.translateBy(x: 30 + CGFloat(k % 10) * 60, y: 10 + CGFloat(1 - k / 10) * 80); d(tctx); tctx.restoreGState()
            }
            if let img = tctx.makeImage() {
                try? NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])?
                    .write(to: URL(fileURLWithPath: dir).appendingPathComponent("toys.png"))
            }
        }
        let poses: [(String, Pose, AnimState)] = [
            ("climb", { var c = Pose(); c.stand = 1; c.climb = 1; return c }(), walkAnim),
            ("knead", knead, kneadAnim), ("belly", belly, AnimState()), ("loaf", loaf, AnimState()),
            ("hook", hook, walkAnim), ("blep", sit, blepAnim),
            ("sit", sit, AnimState()), ("walk", walk, walkAnim), ("sleep", sleep, AnimState()),
            ("yawn", yawn, AnimState()), ("stretch", stretch, AnimState()), ("happy", happy, AnimState()),
            ("held", held, AnimState()), ("doze", doze, AnimState()),
            ("eat", eat, AnimState()), ("bat", bat, AnimState()), ("meow", meow, AnimState()),
            ("groom", groom, AnimState()), ("startle", startle, AnimState()), ("lounge", lounge, AnimState()),
            ("pounce", pounce, hopAnim),
        ]
        let scale: CGFloat = 3
        let W = 180 * scale, H = 145 * scale
        for (name, pose, anim) in poses {
            let ctx = CGContext(data: nil, width: Int(W), height: Int(H), bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            if !clear {
                ctx.setFillColor(CGColor(red: 0.85, green: 0.88, blue: 0.93, alpha: 1))
                ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
            }
            NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
            ctx.translateBy(x: W / 2, y: 10 * scale)
            ctx.scaleBy(x: scale, y: scale)
            if name == "bat" { ctx.saveGState(); ctx.translateBy(x: 34, y: 0); ItemRenderer.drawYarn(ctx, angle: 0.4); ctx.restoreGState() }
            CatRenderer.draw(ctx, pose: pose, anim: anim)
            if name == "climb" { ctx.setFillColor(CGColor(gray: 0.97, alpha: 1)); ctx.fill(CGRect(x: 45, y: -10, width: 60, height: 160)); ctx.setStrokeColor(CGColor(gray: 0.6, alpha: 1)); ctx.stroke(CGRect(x: 45, y: -10, width: 60, height: 160)) }
            if name == "eat" { ctx.saveGState(); ctx.translateBy(x: 36, y: 0); ItemRenderer.drawBowl(ctx, amount: 70); ctx.restoreGState() }
            if name == "pounce" { CatRenderer.drawButterfly(ctx, at: P(52, 128), time: 0.3, alpha: 1) }
            if name == "lounge" { ctx.saveGState(); ctx.translateBy(x: -60, y: 0); ItemRenderer.drawGift(ctx, variant: 0); ctx.translateBy(x: 120, y: 0); ItemRenderer.drawGift(ctx, variant: 1); ctx.restoreGState() }
            if name == "meow" { CatRenderer.drawText(ctx, "Miau!", at: P(34, 104), size: 11, alpha: 1, bubble: true) }
            if name == "sleep" { CatRenderer.drawZ(ctx, at: P(34, 52), size: 13, alpha: 0.8) }
            if name == "happy" { CatRenderer.drawHeart(ctx, at: P(10, 96), size: 11, alpha: 1) }
            if name == "startle" { CatRenderer.drawText(ctx, "!", at: P(30, 108), size: 16, alpha: 0.8, bubble: false) }
            let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
    }

    /// Bildfolge für die animierte Büsi auf der Website (nahtlose Schleife, transparent).
    /// Schwanz wedelt, sie atmet, zuckt mit dem Ohr, blinzelt und schaut einmal frech mit der Zungenspitze.
    static func renderHeroFrames(to dir: String, frames n: Int = 72) {
        Palette.coat = CoatVariant.orange.coat
        let scale: CGFloat = 3
        let W = 180 * scale, H = 145 * scale
        func bump(_ i: Int, _ start: Int, _ len: Int) -> CGFloat {   // 0 → 1 → 0 innerhalb [start, start+len)
            guard i >= start, i < start + len else { return 0 }
            return sin(CGFloat(i - start + 1) / CGFloat(len + 1) * .pi)
        }
        for i in 0..<n {
            let t = CGFloat(i) / CGFloat(n)
            var p = Pose(); p.stand = 1; p.tailHook = 1; p.tailEnergy = 0.7
            p.headTilt = 0.1 + 0.05 * sin(t * 2 * .pi)
            var a = AnimState()
            a.tailPhase = t * 4 * .pi
            a.breathPhase = t * 6 * .pi
            a.time = t * 4
            a.blink = max(bump(i, 22, 4), bump(i, 60, 4))
            a.earR = bump(i, 8, 5) * 0.9
            a.look = CGPoint(x: 0.25 * sin(t * 2 * .pi), y: 0.1)
            a.blep = min(1, bump(i, 36, 14) * 1.6)
            let ctx = CGContext(data: nil, width: Int(W), height: Int(H), bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
            ctx.translateBy(x: W / 2, y: 10 * scale)
            ctx.scaleBy(x: scale, y: scale)
            CatRenderer.draw(ctx, pose: p, anim: a)
            let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
            try? rep.representation(using: .png, properties: [:])?
                .write(to: URL(fileURLWithPath: dir).appendingPathComponent(String(format: "hero-%03d.png", i)))
        }
    }

    /// App-Symbol (1024 × 1024): Büsi auf einem warmen, abgerundeten Quadrat.
    static func renderIcon(to path: String) {
        let n = 1024
        guard let ctx = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        // Fläche nach Apples Raster: 824 pt mit runden Ecken, leichter Schatten
        let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
        let shape = CGPath(roundedRect: tile, cornerWidth: 186, cornerHeight: 186, transform: nil)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 28, color: CGColor(gray: 0, alpha: 0.28))
        ctx.addPath(shape); ctx.setFillColor(CGColor(red: 1, green: 0.93, blue: 0.84, alpha: 1)); ctx.fillPath()
        ctx.restoreGState()
        ctx.saveGState()
        ctx.addPath(shape); ctx.clip()
        let grad = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                              colors: [CGColor(red: 1.0, green: 0.95, blue: 0.88, alpha: 1),
                                       CGColor(red: 0.99, green: 0.84, blue: 0.70, alpha: 1)] as CFArray,
                              locations: [0, 1])!
        ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: 924), end: CGPoint(x: 0, y: 100), options: [])
        // Büsi sitzend, Kopf leicht schief
        Palette.coat = CoatVariant.orange.coat
        ctx.translateBy(x: 520, y: 182)
        ctx.scaleBy(x: 6.5, y: 6.5)
        var p = Pose()
        p.headTilt = 0.12
        CatRenderer.draw(ctx, pose: p, anim: AnimState())
        ctx.restoreGState()
        if let img = ctx.makeImage() {
            let rep = NSBitmapImageRep(cgImage: img)
            try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
        }
    }

    /// Vorschaubild für Links (1200 × 630): Titel links, Büsi rechts.
    static func renderOG(to path: String) {
        let W = 1200, H = 630
        guard let ctx = CGContext(data: nil, width: W, height: H, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
        let grad = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!,
                              colors: [CGColor(red: 1.0, green: 0.97, blue: 0.93, alpha: 1),
                                       CGColor(red: 0.99, green: 0.86, blue: 0.73, alpha: 1)] as CFArray,
                              locations: [0, 1])!
        ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: CGFloat(H)), end: CGPoint(x: 0, y: 0), options: [])
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        let ink = NSColor(calibratedRed: 0.23, green: 0.16, blue: 0.13, alpha: 1)
        let soft = NSColor(calibratedRed: 0.48, green: 0.38, blue: 0.33, alpha: 1)
        NSAttributedString(string: "Büsi", attributes: [.font: NSFont.systemFont(ofSize: 120, weight: .heavy), .foregroundColor: ink])
            .draw(at: NSPoint(x: 80, y: 330))
        NSAttributedString(string: "Eine kleine Katze\nfür deinen Mac.", attributes: [.font: NSFont.systemFont(ofSize: 52, weight: .semibold), .foregroundColor: ink])
            .draw(at: NSPoint(x: 84, y: 180))
        NSAttributedString(string: "gratis · offline · buesi.app", attributes: [.font: NSFont.systemFont(ofSize: 30, weight: .regular), .foregroundColor: soft])
            .draw(at: NSPoint(x: 86, y: 110))
        NSGraphicsContext.restoreGraphicsState()
        Palette.coat = CoatVariant.orange.coat
        ctx.saveGState()
        ctx.translateBy(x: 900, y: 70)
        ctx.scaleBy(x: 3.9, y: 3.9)
        var p = Pose(); p.stand = 1; p.tailHook = 1; p.tailEnergy = 0.6; p.headTilt = 0.1
        var a = AnimState(); a.gait = 1; a.walkPhase = 0.9
        CatRenderer.draw(ctx, pose: p, anim: a)
        CatRenderer.drawHeart(ctx, at: P(18, 112), size: 12, alpha: 1)
        ctx.restoreGState()
        if let img = ctx.makeImage() {
            try? NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
        }
    }
}
