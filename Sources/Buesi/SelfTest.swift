import AppKit

/// Entwickler-Hilfe: `Buesi --selftest [läufe] [minuten]` – spielt im Zeitraffer viele Stunden
/// Katzenleben mit zufälligen Fenstern, Bildschirmen und Nutzeraktionen durch und prüft dabei
/// laufend die Invarianten aus TESTKONZEPT.md. Nur mit CFFIXED_USER_HOME starten (schreibt UserDefaults).
enum SelfTest {

    // MARK: Gefälschte Welt

    final class FakeWorld: CatWorld {
        var bowl: (x: CGFloat, y: CGFloat, amount: CGFloat)?
        var balls: [(x: CGFloat, y: CGFloat, vx: CGFloat, vy: CGFloat)] = []
        /// Überraschungs-Möbel (Karton, Tüte, Kissen, Katzenbaum)
        var furniture: (kind: DesktopItem.Kind, x: CGFloat, y: CGFloat)?
        var hasGift = false
        var giftAge: CGFloat = 0
        var toyName = "Wollknäuel"

        func foodBowl() -> (x: CGFloat, y: CGFloat, amount: CGFloat)? { bowl }
        func ball(near x: CGFloat) -> (x: CGFloat, y: CGFloat, vx: CGFloat)? {
            balls.min { abs($0.x - x) < abs($1.x - x) }.map { ($0.x, $0.y, $0.vx) }
        }
        func eat(_ amount: CGFloat) -> CGFloat {
            guard let b = bowl else { return 0 }
            let a = min(amount, b.amount)
            bowl!.amount -= a
            if bowl!.amount <= 0.01 { bowl = nil }
            return a
        }
        func kickBall(vx: CGFloat, vy: CGFloat) {
            guard !balls.isEmpty else { return }
            balls[0].vx = vx
            balls[0].vy = vy
        }
        func placeGift(x: CGFloat, y: CGFloat, variant: Int) { hasGift = true; giftAge = 0 }
        func obstacles() -> [(kind: DesktopItem.Kind, x: CGFloat, y: CGFloat)] {
            var o: [(kind: DesktopItem.Kind, x: CGFloat, y: CGFloat)] = []
            if let f = furniture { o.append(f) }
            if let b = bowl { o.append((.bowl, b.x, b.y)) }
            return o
        }
        func spot(_ kind: DesktopItem.Kind) -> (x: CGFloat, y: CGFloat)? {
            guard let f = furniture, f.kind == kind else { return nil }
            return (f.x, f.y)
        }

        func update(dt: CGFloat, floor: (CGFloat) -> (CGFloat, CGFloat, CGFloat)) {
            for i in balls.indices {
                var b = balls[i]
                let (fy, lo, hi) = floor(b.x)
                b.vy -= 1500 * dt
                b.y += b.vy * dt
                if b.y <= fy { b.y = fy; b.vy = b.vy < -80 ? -b.vy * 0.4 : 0 }
                b.vx *= exp(-1.3 * dt)
                if abs(b.vx) < 2 { b.vx = 0 }
                b.x += b.vx * dt
                if b.x < lo { b.x = lo; b.vx = abs(b.vx) * 0.5 }
                if b.x > hi { b.x = hi; b.vx = -abs(b.vx) * 0.5 }
                balls[i] = b
            }
            if hasGift { giftAge += dt; if giftAge > 40 { hasGift = false } }
        }
    }

    struct Win { var id: Int; var rect: CGRect; var widget = false }

    // MARK: Simulation eines Laufs

    final class Run {
        /// Bodenbereiche der Bildschirme (Boden = minY) und das Dock als Stufe auf Bildschirm 0
        let screens: [CGRect]
        let dock: Platform?
        let config: Int
        let cat = Cat()
        lazy var behavior = BehaviorEngine(cat: cat)
        let world = FakeWorld()
        var wins: [Win] = []
        var home = 0
        var canTravel = true
        var mouse = CGPoint(x: 1200, y: 300)
        var mouseTarget = CGPoint(x: 1200, y: 300)
        var userIdle: Double = 0
        var laser = false
        var laserUntil: CGFloat = 0
        var holding: CGFloat = -1
        var t: CGFloat = 0
        var startHour = Int.random(in: 0..<24)
        var season = [Season.spring, .summer, .autumn, .winter].randomElement()!
        var birthday = CGFloat.random(in: 0...1) < 0.1
        var ride: (id: Int, anchorX: CGFloat)?
        var lostTimer: CGFloat = 0
        var nextWinID = 100
        var trace: [String] = []
        var lastActivity = ""
        var violations: [(String, String, [String])] = []
        // Merker für zeitliche Invarianten
        var outsideFor: CGFloat = 0
        var behindDockFor: CGFloat = 0
        var noProgressFor: CGFloat = 0
        var lastX: CGFloat = 0
        var missingSurfaceFor: CGFloat = 0
        var changes: [CGFloat] = []
        var feedAt: CGFloat? = nil
        var callAt: CGFloat? = nil
        var stats: [String: Int] = [:]

        init(config c: Int) {
            config = c
            switch c {
            case 0:   // Studio Display + Laptop, Dock als Stufe
                screens = [CGRect(x: 0, y: 0, width: 2560, height: 1440), CGRect(x: 2560, y: 0, width: 1440, height: 900)]
                dock = Platform(id: DesktopWorld.dockID, isFront: false, minX: 584, maxX: 1976, y: 60, anchorX: 584)
            case 1:   // nur Laptop, Dock füllt die Breite → sie läuft oben darauf
                screens = [CGRect(x: 0, y: 60, width: 1440, height: 840)]
                dock = nil
            default:  // Dock links fast am Rand: links kein Boden
                screens = [CGRect(x: 0, y: 0, width: 1440, height: 900)]
                dock = Platform(id: DesktopWorld.dockID, isFront: false, minX: 60, maxX: 1200, y: 60, anchorX: 60)
            }
            cat.personality = .random()
            cat.needs.energy = .random(in: 10...100)
            cat.needs.satiety = .random(in: 20...100)
            cat.needs.affection = .random(in: 0...100)
            behavior.world = world
            behavior.onTravel = { [weak self] idx in self?.teleport(idx) }
            for _ in 0..<Int.random(in: 0...5) { addWindow() }
            for _ in 0..<[0, 1, 1, 2, 4].randomElement()! { addWidget() }
            let e = env()
            cat.x = e.maxX + 120
            cat.y = e.groundY
            behavior.begin(env: e)
        }

        func screenIndex(_ x: CGFloat) -> Int { screens.count > 1 && x >= screens[1].minX ? 1 : 0 }

        func addWindow() {
            let sc = screens.randomElement()!
            let w = CGFloat.random(in: 140...1400), h = CGFloat.random(in: 90...sc.height - 40)
            let x = CGFloat.random(in: sc.minX - 100...sc.maxX - w + 100)
            let y = sc.minY + (Bool.random() ? 0 : CGFloat.random(in: 0...max(0, sc.height - h - 30)))
            // vor den Widgets einreihen (die liegen hinter allen Fenstern)
            wins.insert(Win(id: nextWinID, rect: CGRect(x: x, y: y, width: w, height: h)), at: wins.firstIndex { $0.widget } ?? wins.count)
            nextWinID += 1
        }

        /// Desktop-Widget: klein, schwebt irgendwo auf dem Schreibtisch, hinter allen Fenstern
        func addWidget() {
            let sc = screens.randomElement()!
            let size = [CGSize(width: 170, height: 170), CGSize(width: 360, height: 170), CGSize(width: 360, height: 380)].randomElement()!
            let x = CGFloat.random(in: sc.minX + 8...sc.maxX - size.width - 8)
            let y = CGFloat.random(in: sc.minY + 40...max(sc.minY + 41, sc.maxY - size.height - 40))
            wins.append(Win(id: nextWinID, rect: CGRect(origin: P(x, y), size: size), widget: true))
            nextWinID += 1
        }

        func platforms() -> [Platform] {
            var out: [Platform] = []
            for (i, w) in wins.enumerated() {
                let r = w.rect, top = r.maxY
                let s = screenIndex(r.midX), sc = screens[s]
                guard top + 82 <= sc.maxY - 25, top > sc.minY + 70 else { continue }
                // weiter vorne liegende Fenster verdecken Teile
                var segs: [(CGFloat, CGFloat)] = [(max(r.minX, sc.minX), min(r.maxX, sc.maxX))]
                for f in wins[..<i] where f.rect.minY < top + 82 && f.rect.maxY > top - 6 {
                    var o: [(CGFloat, CGFloat)] = []
                    for sg in segs {
                        if f.rect.maxX <= sg.0 || f.rect.minX >= sg.1 { o.append(sg); continue }
                        if f.rect.minX > sg.0 { o.append((sg.0, f.rect.minX)) }
                        if f.rect.maxX < sg.1 { o.append((f.rect.maxX, sg.1)) }
                    }
                    segs = o
                }
                for sg in segs where sg.1 - sg.0 >= 96 {
                    out.append(Platform(id: w.id, isFront: i == 0 && !w.widget, minX: sg.0, maxX: sg.1, y: top, anchorX: r.minX,
                                        winMinX: r.minX, winMaxX: r.maxX, bottom: r.minY, isWidget: w.widget))
                }
            }
            if home == 0, let d = dock { out.append(d) }
            if let f = world.furniture, f.kind == .tree {
                out.append(Platform(id: DesktopWorld.treeID, isFront: false, minX: f.x - DesktopItem.treeHalf, maxX: f.x + DesktopItem.treeHalf,
                                    y: f.y + DesktopItem.treeTop, anchorX: f.x))
            }
            return out
        }

        func hideSpots() -> [HideSpot] {
            var out: [HideSpot] = []
            for (i, w) in wins.enumerated() {
                let r = w.rect
                let sc = screens[screenIndex(r.midX)]
                guard r.minY <= sc.minY + 30, r.maxY > sc.minY + 120 else { continue }
                for (edge, dir) in [(r.minX, CGFloat(1)), (r.maxX, CGFloat(-1))] {
                    guard edge > sc.minX + 110, edge < sc.maxX - 110 else { continue }
                    let outside = P(edge - dir * 60, sc.minY + 40), inside = P(edge + dir * 20, sc.minY + 40)
                    if wins[..<i].contains(where: { $0.rect.contains(outside) || $0.rect.contains(inside) }) { continue }
                    out.append(HideSpot(edgeX: edge, dir: dir, windowNumber: w.id))
                }
            }
            return out
        }

        func env() -> Environment {
            let vf = screens[home]
            var e = Environment(minX: vf.minX + 40, maxX: vf.maxX - 40, screenMinX: vf.minX, screenMaxX: vf.maxX,
                                groundY: vf.minY, mouse: mouse, userIdle: userIdle,
                                hour: (startHour + Int(t / 3600)) % 24, scale: 1)
            e.floorY = vf.minY
            e.floorMinX = e.minX
            e.floorMaxX = e.maxX
            let pls = platforms()
            e.platforms = pls.filter { $0.maxX > vf.minX && $0.minX < vf.maxX && $0.y > vf.minY && $0.y < vf.maxY }
            e.hideSpots = hideSpots().filter { $0.edgeX > vf.minX && $0.edgeX < vf.maxX }
            e.screens = screens
            e.home = home
            e.canTravel = canTravel
            e.mouseScreen = screens.firstIndex { $0.contains(mouse) }
            e.laser = laser ? mouse : nil
            e.laserName = "Laserpunkt"
            e.season = season
            e.birthday = birthday
            if let sid = cat.surfaceID, !pls.contains(where: { $0.id == sid }) {
                e.surface = .window
                e.groundY = cat.y
            } else if let sid = cat.surfaceID, let pl = pls.filter({ $0.id == sid }).min(by: { dist($0) < dist($1) }) {
                e.surface = .window
                e.onWidget = pl.isWidget
                e.groundY = pl.y
                if pl.maxX - pl.minX > 44 { e.minX = pl.minX + 22; e.maxX = pl.maxX - 22 }
                else { e.minX = (pl.minX + pl.maxX) / 2; e.maxX = e.minX }
            }
            return e
        }

        func dist(_ p: Platform) -> CGFloat { max(p.minX - cat.x, 0, cat.x - p.maxX) }

        func teleport(_ idx: Int) {
            let fromMid = screens[home].midX
            home = idx
            let vf = screens[idx]
            cat.x = vf.midX >= fromMid ? vf.minX - 70 : vf.maxX + 70
            cat.y = vf.minY
            cat.surfaceID = nil
            behavior.enteredScreen(env: env())
        }

        func updateRide(dt: CGFloat) {
            guard let sid = cat.surfaceID else { ride = nil; lostTimer = 0; return }
            if behavior.isBusy { return }
            let cands = platforms().filter { $0.id == sid }
            guard let first = cands.first else { lose(); return }
            if let r = ride, r.id == sid, first.anchorX != r.anchorX { cat.x += first.anchorX - r.anchorX }
            ride = (sid, first.anchorX)
            let vf = screens[home]
            if cat.x < vf.minX || cat.x > vf.maxX {
                if canTravel { home = screenIndex(cat.x) }
                else { cat.x = clamp(cat.x, vf.minX + 40, vf.maxX - 40); lose(); return }
            }
            if cands.contains(where: { cat.x >= $0.minX - 14 && cat.x <= $0.maxX + 14 }) { lostTimer = 0 }
            else { lostTimer += dt; if lostTimer > 0.35 { lose() } }
        }

        func lose() { ride = nil; lostTimer = 0; behavior.surfaceLost() }

        func count(_ k: String) { stats[k, default: 0] += 1 }

        // MARK: Zufällige Ereignisse

        func randomEvent() {
            let e = env()
            let r = Int.random(in: 0..<100)
            if r >= 12 && r < 80 { feedAt = nil }       // andere Ablenkung: Füttern-Regel gilt nicht mehr
            switch r {
            case 0..<12:                                  // Füttern
                count("füttern")
                var x = cat.x + cat.facing * 120
                if x < e.floorMinX || x > e.floorMaxX { x = cat.x - cat.facing * 120 }
                x = clamp(x, e.floorMinX, e.floorMaxX)
                if home == 0, let d = dock, x > d.minX - 50, x < d.maxX + 50 {
                    x = (x < (d.minX + d.maxX) / 2 && d.minX - 50 > e.floorMinX) || d.maxX + 50 > e.floorMaxX ? d.minX - 50 : d.maxX + 50
                }
                world.bowl = (x, e.floorY, 100)
                if !laser && cat.satiety < 50 && !behavior.isAsleep && !behavior.isBusy && e.onFloor { feedAt = t }
                behavior.foodPlaced(env: e)
            case 12..<22:                                 // Spielzeug
                count("spielen")
                world.balls = [(clamp(cat.x + 150, e.floorMinX, e.floorMaxX), e.floorY + 200, 0, 0)]
                behavior.playRequested(env: e)
            case 22..<27:                                 // Laser
                count("laser")
                laser = true
                laserUntil = t + .random(in: 3...120)
            case 27..<30:
                count("schmetterling")
                behavior.butterflyRequested(env: e)
            case 30..<42:                                 // Rufen
                count("rufen")
                mouseTarget = P(CGFloat.random(in: screens[0].minX...screens.last!.maxX), .random(in: 0...400))
                mouse = mouseTarget
                behavior.call(env: env())
            case 42..<52:
                count("streicheln")
                behavior.pet(env: e)
            case 52..<60:                                 // Hochheben
                count("tragen")
                behavior.beginHold()
                holding = .random(in: 0.5...3)
            case 60..<64:
                count("schlafen legen")
                behavior.sendToSleep(env: e)
            case 64..<67:
                count("aufwecken")
                behavior.wake()
            case 67..<72:                                 // Überraschungs-Möbel
                if world.furniture == nil {
                    let k = DesktopItem.furnitureKinds.randomElement()!
                    count("möbel: \(k.rawValue)")
                    // wie in der App: nicht direkt unter Büsi
                    var x = CGFloat.random(in: e.floorMinX + 60...e.floorMaxX - 60)
                    for _ in 0..<12 where abs(x - cat.x) < 130 { x = CGFloat.random(in: e.floorMinX + 60...e.floorMaxX - 60) }
                    world.furniture = (k, x, e.floorY)
                    behavior.furnitureAppeared(k, env: env())
                } else if Bool.random() {
                    // Rechtsklick: weg, auch wenn sie gerade drin oder oben ist
                    if behavior.inBox || cat.surfaceID == DesktopWorld.treeID { count("rechtsklick (besetzt)") }
                    world.furniture = nil
                } else if !behavior.inBox && cat.surfaceID != DesktopWorld.treeID { world.furniture = nil }
            case 72..<76:                                 // Bildschirm wählen
                count("bildschirm")
                if Bool.random() {
                    canTravel = true
                } else {
                    canTravel = false
                    let i = Int.random(in: 0..<screens.count)
                    if i != home { cat.surfaceID = nil; behavior.reset(); teleport(i) }
                }
            case 76..<80:                                 // verstecken/zurückholen
                count("verstecken")
                cat.surfaceID = nil
                let e2 = env()
                cat.x = clamp(cat.x, e2.minX, e2.maxX)
                cat.y = e2.groundY
            case 80..<88:                                 // Fenster verschieben
                count("fenster verschieben")
                if !wins.isEmpty {
                    let i = Int.random(in: 0..<wins.count)
                    wins[i].rect.origin.x += .random(in: -300...300)
                    if Bool.random() { wins[i].rect.origin.y = max(0, wins[i].rect.origin.y + .random(in: -200...200)) }
                }
            case 88..<93:
                count("fenster schliessen")
                if !wins.isEmpty { wins.remove(at: Int.random(in: 0..<wins.count)) }
            default:
                count("fenster öffnen")
                if wins.count < 7 { addWindow() }
                if Bool.random(), let i = wins.lastIndex(where: { !$0.widget }) { wins.insert(wins.remove(at: i), at: 0) }   // nach vorne holen
            }
        }

        // MARK: Ein Schritt

        func step(dt: CGFloat) {
            t += dt
            // Maus: mal ruhig, mal unterwegs
            if CGFloat.random(in: 0...1) < dt * 0.3 {
                mouseTarget = P(.random(in: screens[0].minX...screens.last!.maxX), .random(in: 0...700))
            }
            let d = hypot(mouseTarget.x - mouse.x, mouseTarget.y - mouse.y)
            if d > 1 {
                let k = min(1, 600 * dt / d)
                mouse = P(lerp(mouse.x, mouseTarget.x, k), lerp(mouse.y, mouseTarget.y, k))
                userIdle = 0
            } else { userIdle += Double(dt) }
            if laser && t > laserUntil { laser = false }

            if holding >= 0 {
                holding -= dt
                cat.x = mouse.x
                cat.y = mouse.y
                if holding < 0 {
                    home = screenIndex(cat.x)
                    behavior.endHold()
                }
            }
            updateRide(dt: dt)
            let e = env()
            behavior.update(dt: dt, env: e)
            world.update(dt: dt) { x in
                let s = self.screens[self.screenIndex(x)]
                return (s.minY, s.minX + 40, s.maxX - 40)
            }
            check(dt: dt, env: env())
        }

        // MARK: Invarianten

        func fail(_ id: String, _ msg: String) {
            let a = behavior.activity.rawValue
            violations.append(("\(id) \(a)", String(format: "t=%.1f %@ | %@", t, msg, state()), trace))
        }

        func state() -> String {
            String(format: "%@ p=%@ x=%.0f y=%.0f surf=%@ home=%d cfg=%d", behavior.activity.rawValue, "\(behavior.purpose)",
                   cat.x, cat.y, cat.surfaceID.map(String.init) ?? "-", home, config)
        }

        static let limits: [BehaviorEngine.Activity: CGFloat] = [
            .idle: 12, .walk: 150, .run: 150, .doze: 15, .sleep: 3300, .wake: 8, .petted: 12, .falling: 8,
            .eat: 20, .play: 30, .meow: 4, .purr: 14, .groom: 14, .lounge: 85, .tailChase: 7, .butterfly: 12,
            .startle: 3, .hide: 30, .gift: 4, .jump: 3, .peek: 140, .sniff: 6, .laser: 250, .knead: 8, .rub: 10,
            .climbWall: 40, .scratch: 7,
        ]

        func check(dt: CGFloat, env e: Environment) {
            let a = behavior.activity
            let line = state()
            if a.rawValue != lastActivity {
                lastActivity = a.rawValue
                trace.append(String(format: "%.1f ", t) + line)
                if trace.count > 14 { trace.removeFirst() }
                changes.append(t)
                if a == .duck { count("✓ versteckt sich hinter Widget") }
                if a == .scratch { count("✓ kratzt am Katzenbaum") }
                if cat.surfaceID == DesktopWorld.treeID && !behavior.isBusy { count("✓ auf dem Katzenbaum") }
                if behavior.inBox, let f = world.furniture { count("✓ in/auf \(f.kind.rawValue)") }
                if e.onWidget { count("auf widget (wechsel)") }
                if a == .jump, wins.contains(where: { $0.widget }) { count("sprung (mit widgets)") }
            }
            // I1
            if !cat.x.isFinite || !cat.y.isFinite || !behavior.target.stand.isFinite || !behavior.speed.isFinite {
                fail("I1", "NaN"); return
            }
            // I2
            if cat.satiety < 15 - 0.01 { fail("I2", "Sättigung \(cat.satiety)") }
            // I5
            if a != .held, let lim = Self.limits[a], behavior.elapsed > lim {
                fail("I5", String(format: "läuft seit %.0f s", behavior.elapsed))
                behavior.reset()
            }
            // I3: ausserhalb des eigenen Bildschirms
            let vf = screens[home]
            let outside = cat.x < vf.minX - 20 || cat.x > vf.maxX + 20
            if outside && a != .held && a != .hide { outsideFor += dt } else { outsideFor = 0 }
            if outsideFor > 15 { fail("I3", "unsichtbar ausserhalb"); outsideFor = -1000 }
            // I4: hinter dem Dock
            if home == 0, let d = dock, cat.surfaceID == nil, !behavior.isBusy, cat.x > d.minX - 2, cat.x < d.maxX + 2 {
                behindDockFor += dt
            } else { behindDockFor = 0 }
            if behindDockFor > 0.5 { fail("I4", "steht hinter dem Dock"); behindDockFor = -1000 }
            // I6: läuft ohne voranzukommen
            if (a == .walk || a == .run) && abs(cat.x - lastX) < 0.01 { noProgressFor += dt } else { noProgressFor = 0 }
            lastX = cat.x
            if noProgressFor > 4 { fail("I6", "läuft auf der Stelle"); noProgressFor = -1000 }
            // I7: Flattern
            changes.removeAll { $0 < t - 5 }
            if changes.count > 25 { fail("I7", "\(changes.count) Wechsel in 5 s"); changes.removeAll() }
            // I8: schwebt
            let airborneActs: Set<BehaviorEngine.Activity> = [.jump, .falling, .held, .climbWall]
            if !airborneActs.contains(a) {
                if cat.surfaceID == nil && abs(cat.y - screens[home].minY) > 0.5 { fail("I8", "schwebt ohne Fläche") }
                if cat.surfaceID != nil && abs(cat.y + behavior.sink - e.groundY) > 0.5 { fail("I8", "nicht auf ihrer Fläche") }
                // I12: steckt nur hinter einem Widget und nur beim Versteckspiel
                if (behavior.sink > 1 && !e.onWidget) || (a != .duck && behavior.sinkTarget > 0) { fail("I12", "steckt ohne Versteckspiel hinter der Kante") }
            }
            // I9: Fläche existiert
            if let sid = cat.surfaceID, !behavior.isBusy, !platforms().contains(where: { $0.id == sid }) {
                missingSurfaceFor += dt
            } else { missingSurfaceFor = 0 }
            if missingSurfaceFor > 0.6 { fail("I9", "Fläche existiert nicht mehr"); missingSurfaceFor = -1000 }
            // I14: liegt nicht halb vor Karton, Tüte, Kissen oder Katzenbaum
            let resting: Set<BehaviorEngine.Activity> = [.sleep, .doze, .lounge, .knead]
            if resting.contains(a), e.onFloor, !behavior.inBox, behavior.elapsed > 0.5, let f = world.furniture,
               abs(f.y - e.floorY) < 4, abs(f.x - cat.x) < DesktopItem.footprint(f.kind) + 10 {
                fail("I14", "liegt vor \(f.kind.rawValue)")
            }
            // I13: sitzt nur in etwas, das auch da ist; kratzt nur am Katzenbaum
            if behavior.inBox {
                let ok = world.furniture.map { $0.kind == behavior.nestKind && abs($0.x - cat.x) < 20 } ?? false
                if !ok { fail("I13", "sitzt in nichts") }
            }
            if a == .scratch && world.furniture?.kind != .tree && behavior.elapsed > 0.1 { fail("I13", "kratzt ohne Katzenbaum") }
            // I11: Füttern → fressen
            if let f = feedAt {
                if a == .eat { feedAt = nil; count("✓ frisst nach füttern") }
                else if t - f > 60 { feedAt = nil; fail("I11", "frisst nicht nach füttern") }
            }
        }
    }

    // MARK: Ablauf

    static func run(runs: Int, minutes: Double) {
        guard ProcessInfo.processInfo.environment["CFFIXED_USER_HOME"] != nil else {
            print("Bitte mit CFFIXED_USER_HOME=<testordner> starten (schützt deinen echten Spielstand).")
            exit(2)
        }
        var byKind: [String: (count: Int, example: String, trace: [String])] = [:]
        var stats: [String: Int] = [:]
        var activityTime: [String: Double] = [:]
        let start = Date()
        for r in 0..<runs {
            let run = Run(config: r % 3)
            let total = CGFloat(minutes * 60)
            var nextEvent = CGFloat.random(in: 5...60)
            var dt: CGFloat = 1.0 / 30
            while run.t < total {
                if CGFloat.random(in: 0...1) < 0.002 { dt = ([1.0 / 30, 1.0 / 24, 1.0 / 12, 1.0 / 6, 0.1] as [CGFloat]).randomElement()! }
                if run.t > nextEvent {
                    run.randomEvent()
                    nextEvent = run.t + .random(in: 3...90)
                }
                run.step(dt: dt)
                activityTime[run.behavior.activity.rawValue, default: 0] += Double(dt)
                if run.violations.count > 200 { break }
            }
            for (k, msg, tr) in run.violations {
                if let v = byKind[k] { byKind[k] = (v.count + 1, v.example, v.trace) }
                else { byKind[k] = (1, "Lauf \(r): " + msg, tr) }
            }
            for (k, v) in run.stats { stats[k, default: 0] += v }
            print(String(format: "Lauf %3d: %3d Verletzungen", r, run.violations.count)); fflush(stdout)
        }
        print("\n=== \(runs) Läufe × \(Int(minutes)) min, \(Int(Date().timeIntervalSince(start))) s Rechenzeit ===")
        let totalT = activityTime.values.reduce(0, +)
        print("Zeitanteile:", activityTime.sorted { $0.value > $1.value }.map { String(format: "%@ %.1f%%", $0.key, $0.value / totalT * 100) }.joined(separator: ", "))
        print("Ereignisse:", stats.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))
        if byKind.isEmpty { print("✅ Keine Regelverletzungen."); return }
        print("❌ Regelverletzungen:")
        for (k, v) in byKind.sorted(by: { $0.value.count > $1.value.count }) {
            print("\n[\(k)] ×\(v.count)\n  \(v.example)\n  Verlauf:")
            v.trace.forEach { print("    " + $0) }
        }
    }
}
