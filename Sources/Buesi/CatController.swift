import AppKit
import QuartzCore

/// Verbindet Katze, Verhalten, Darstellung, Gegenstände und Fenster. Hält die einzige Animationsschleife.
final class CatController {
    let cat = Cat()
    private(set) lazy var behavior = BehaviorEngine(cat: cat)
    private(set) var items: ItemManager!
    let sound = SoundEngine()
    private let world = DesktopWorld()
    let laser = LaserPointer()

    /// Bildschirm, auf dem Büsi gerade lebt (Index in NSScreen.screens)
    private var homeIndex = 0
    private var ride: (id: Int, anchorX: CGFloat)?
    private var lostTimer: CGFloat = 0
    /// Wann das Überraschungs-Möbel wieder verschwindet bzw. wann wieder eins auftauchen darf
    private var boxUntil: Date?
    private var nextBoxCheck = Date().addingTimeInterval(.random(in: 300...900))
    private var lastFurniture: DesktopItem.Kind?
    /// Zuletzt gewähltes Spielzeug (Spielen bringt jedes Mal etwas anderes)
    private var recentToys: [String] = []
    private var hat: Hat = .none
    private var season: Season = Calendarium.season()
    private var birthday = false
    private var holiday: Holiday? = Calendarium.holiday()
    /// Nächste kleine Feiertags-Überraschung (Konfetti an der Fasnacht, Herzchen am Valentinstag)
    private var nextFestive: CFTimeInterval = CACurrentMediaTime() + .random(in: 20...60)

    private let panel: CatPanel
    private let view: CatView

    private var pose = Pose()
    private var anim = AnimState()
    private var particles: [Particle] = []

    private var timer: Timer?
    private var vsync: VSync?
    private var saveTimer: Timer?
    private var lastTick: CFTimeInterval = 0
    private var lastOrigin = NSPoint(x: -99999, y: -99999)
    private var subpixel = P(0, 0)
    private var fps: Double = 30

    private var nextBlink: CGFloat = 2
    private var blinkT: CGFloat = -1
    private var nextEarTwitch: CGFloat = 4
    private var earT: CGFloat = -1
    private var earSide: CGFloat = 1
    private var slowBlinkT: CGFloat = -1
    private var slowBlinkCooldown: CGFloat = 10
    private var blepT: CGFloat = 40
    private var blepOn = false

    private var grabOffset = CGPoint.zero
    private(set) var isHidden = false
    private var isPaused = false

    /// Grösse der Zeichenfläche in Katzeneinheiten
    private static let canvas = NSSize(width: 180, height: 145)
    private static let groundOffset: CGFloat = 10

    private var scale: CGFloat { Settings.scale }

    enum ParticleKind { case heart, z, text(String, bubble: Bool), confetti(Int), flake }

    struct Particle {
        var kind: ParticleKind
        var p: CGPoint
        var v: CGPoint
        var age: CGFloat = 0
        var life: CGFloat
        var size: CGFloat
    }

    init(state: SaveState?) {
        let s = Settings.scale
        panel = CatPanel(size: NSSize(width: Self.canvas.width * s, height: Self.canvas.height * s))
        view = CatView(frame: NSRect(origin: .zero, size: panel.frame.size))
        view.wantsLayer = true
        view.layerContentsRedrawPolicy = .never
        view.layer?.contentsFormat = .RGBA8Uint   // statt Float16 – deutlich günstiger
        view.controller = self
        panel.contentView = view
        panel.setDesktopLevel()

        if let st = state { cat.apply(st) }
        behavior.onEffect = { [weak self] e in self?.spawn(e) }
        behavior.onTravel = { [weak self] idx in self?.teleport(to: idx) }

        if let i = Self.chosenScreenIndex { homeIndex = i }
        let env = environment()
        cat.x = env.maxX + 120            // startet ausserhalb rechts …
        cat.y = env.groundY
        cat.facing = -1
        anim.facing = -1

        items = ItemManager(catPanel: panel, saved: state?.items ?? [])
        items.onFood = { [weak self] in
            guard let self = self else { return }
            self.behavior.foodPlaced(env: self.environment())
        }
        items.onBallMoved = { [weak self] in
            guard let self = self else { return }
            self.behavior.ballMoved(env: self.environment())
        }
        items.onGiftCollected = { [weak self] in
            self?.spawn(.heart)
            self?.save()
        }
        items.onChange = { [weak self] in self?.save() }
        items.onFurnitureRemoved = { [weak self] in
            // weggeräumt: eine Weile kommt nichts Neues
            self?.boxUntil = nil
            self?.nextBoxCheck = Date().addingTimeInterval(.random(in: 1800...5400))
        }
        behavior.world = items

        cat.onMemory = { [weak self] _ in
            guard let self = self else { return }
            for _ in 0..<3 { self.spawn(.heart) }
            self.save()
        }
        refreshCalendar()

        behavior.begin(env: env)         // … und spaziert herein
    }

    func start() {
        panel.orderFrontRegardless()
        startTimer()
        let st = Timer(timeInterval: 60, repeats: true) { [weak self] _ in self?.save() }
        st.tolerance = 10
        RunLoop.main.add(st, forMode: .common)
        saveTimer = st
        save()
    }

    // MARK: - Speichern

    func makeSaveState() -> SaveState {
        SaveState(name: cat.name, adoptedAt: cat.adoptedAt, lastSeen: Date(),
                  needs: cat.needs, stats: cat.stats, items: items.saves, personality: cat.personality,
                  coat: cat.coat.rawValue, memories: cat.memories)
    }

    func save() { Persistence.save(makeSaveState()) }

    // MARK: - Loop

    /// Takt im Gleichschritt mit dem Bildschirm (CVDisplayLink): jedes Bild kommt gleich lang, nichts ruckelt.
    /// Raten teilen 60 und 120 Hz glatt. Für sehr tiefe Raten (Tiefschlaf) reicht ein sparsamer Timer.
    private func startTimer() {
        guard timer == nil && vsync == nil else { return }
        lastTick = CACurrentMediaTime()
        if fps >= 15, let v = VSync(display: panel.screen.map(Self.displayID), onFrame: { [weak self] period in
            guard let self = self else { return }
            // Bild fällig? (halbe Bildschirm-Periode Spielraum, damit 30 auf 60 Hz exakt jedes zweite trifft)
            if CACurrentMediaTime() - self.lastTick >= 1 / self.fps - period * 0.5 { self.tick() }
        }) {
            vsync = v
            return
        }
        let t = Timer(timeInterval: 1.0 / fps, repeats: true) { [weak self] _ in self?.tick() }
        t.tolerance = 0.1 / fps
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
        vsync?.stop()
        vsync = nil
    }

    /// Bis dann bleibt die Bildrate nach einem Haltungswechsel auf 60
    private var smoothUntil: CFTimeInterval = 0

    /// Bildrate nach Aktivität: Bewegung flüssig, Ruhe sparsam.
    private func adaptFrameRate() {
        var want: Double
        if items.isAnimating || laser.isOn {
            want = 30
        } else {
            // Wach: immer 30 (Schwanz, Ohren, Kopf bewegen sich ständig). Nur Liegen und Schlafen sparen.
            let moving = behavior.speed > 1 || anim.gait > 0.05
            switch behavior.activity {
            case .sleep: want = pose.curl > 0.97 ? 5 : 30
            case .doze, .lounge, .purr: want = moving ? 30 : 15
            default: want = 30
            }
            // Während sie die Haltung wechselt (bücken, hinlegen, aufsitzen …) flüssig zeichnen
            let t = behavior.target
            let settling = abs(pose.stand - t.stand) + abs(pose.curl - t.curl) + abs(pose.eat - t.eat)
                + abs(pose.stretch - t.stretch) + abs(pose.loaf - t.loaf) + abs(pose.belly - t.belly)
                + abs(pose.groom - t.groom) + abs(pose.headDrop - t.headDrop) > 0.04
            // 60 statt 30: schnelle Körperbewegungen sehen sonst auf 120 Hz stufig aus. Danach noch kurz
            // dabeibleiben – jeder Wechsel startet den Takt neu, ständiges Hin und Her würde selbst ruckeln.
            let now = CACurrentMediaTime()
            if settling { smoothUntil = now + 1 }
            if now < smoothUntil { want = 60 }
        }
        if want != fps {
            fps = want
            stopTimer()
            startTimer()
        }
    }

    // Entwickler-Hilfe: BUESI_DEBUG_SEQ="climb,box,…" löst alle 12 s ein Ereignis aus, BUESI_LOG protokolliert.
    private var debugQueue: [String] = (ProcessInfo.processInfo.environment["BUESI_DEBUG_SEQ"] ?? "")
        .split(separator: ",").map { String($0) }
    private let debugLog = ProcessInfo.processInfo.environment["BUESI_LOG"] != nil
    private var debugNext: CFTimeInterval = CACurrentMediaTime() + 8
    private var lastLogged = ""

    private func debugStep(_ now: CFTimeInterval) {
        if !debugQueue.isEmpty && now > debugNext {
            let cmd = debugQueue.removeFirst()
            debugNext = now + 12
            let e = environment()
            print(String(format: "%7.1f ▶︎ %@", now.truncatingRemainder(dividingBy: 10000), cmd),
                  "plattformen:", e.platforms.map { "\($0.id)@\(Int($0.y)) [\(Int($0.minX))–\(Int($0.maxX))]" },
                  "verstecke:", e.hideSpots.count, "dock:", dockSpan.map { "\(Int($0.lowerBound))–\(Int($0.upperBound))" } ?? "-")
            if let k = DesktopItem.furnitureKinds.first(where: { cmd == "new" + $0.rawValue }) {   // newbox, newbag, newcushion, newtree
                if let f = items.furniture { items.vanish(f) }
                spawnBox(k)
            }
            else if cmd == "play" { play() }
            else if cmd == "feed" { feed() }
            else if cmd == "call" { call() }
            else { behavior.debugTrigger(cmd, env: environment()) }
        }
        if debugLog {
            let line = "\(behavior.activity) surf=\(cat.surfaceID.map(String.init) ?? "-") home=\(homeIndex) box=\(behavior.inBox) fps=\(Int(fps))"
            if line != lastLogged {
                lastLogged = line
                print(String(format: "%7.1f %@ x=%.0f y=%.0f α=%.2f", now.truncatingRemainder(dividingBy: 10000), line, cat.x, cat.y, panel.alphaValue))
                fflush(stdout)
            }
        }
    }

    private func tick() {
        let now = CACurrentMediaTime()
        debugStep(now)
        let dt = CGFloat(min(0.1, now - lastTick))
        lastTick = now

        let onWindow = cat.surfaceID.map { $0 >= 0 } ?? false
        world.refresh(interval: onWindow ? 0.12 : 1.5, scale: scale)
        laser.update()
        updateRide(dt: dt)
        let env = environment()
        behavior.update(dt: dt, env: env)
        pose.approach(behavior.target, speed: behavior.transitionSpeed, dt: dt)
        updateAnim(dt: dt, env: env)
        updateParticles(dt: dt)
        updateFestive()
        updateBell()
        updateSounds()
        items.update(dt: dt)
        items.bowlInFront = behavior.activity == .eat
        updateSurprise()
        positionWindow()
        updateAlpha(dt: dt)

        view.present()
        adaptFrameRate()
    }

    private func updateAnim(dt: CGFloat, env: Environment) {
        anim.time += dt
        anim.tailPhase = (anim.tailPhase + dt * lerp(1.6, 2.8, pose.tailEnergy)).truncatingRemainder(dividingBy: 2 * .pi)
        anim.breathPhase = (anim.breathPhase + dt * 2 * .pi / lerp(2.8, 4.4, pose.curl)).truncatingRemainder(dividingBy: 2 * .pi)

        // Laufzyklus
        let spd = behavior.speed
        anim.walkPhase += dt * spd / (spd > 90 ? 7.5 : 5.2)
        anim.groundLift = behavior.groundLift
        anim.hop = behavior.hop
        anim.airborne = behavior.airborne
        anim.hat = hat
        anim.collar = Settings.collar
        anim.initial = cat.name.first.map { String($0).uppercased() } ?? "B"
        anim.gait = approach(anim.gait, clamp(spd / 30, 0, 1) * pose.stand * (1 - pose.stretch), speed: 8, dt: dt)

        // Blickrichtung weich
        anim.look.x = approach(anim.look.x, behavior.lookTarget.x, speed: 7, dt: dt)
        anim.look.y = approach(anim.look.y, behavior.lookTarget.y, speed: 7, dt: dt)

        // Drehen
        anim.facing = approach(anim.facing, cat.facing, speed: 14, dt: dt)

        // Langsames Blinzeln – der „Katzenkuss“, wenn dein Mauszeiger ruhig bei ihr ist
        slowBlinkCooldown -= dt
        if slowBlinkT < 0 && slowBlinkCooldown <= 0 && blinkT < 0 && env.userIdle > 1.0 && pose.eyeOpen > 0.5 {
            let head = P(cat.x + cat.facing * 25 * scale, cat.y + 60 * scale)
            let near = hypot(env.mouse.x - head.x, env.mouse.y - head.y) < 230 * scale
            if near && [.idle, .lounge, .hide, .peek].contains(behavior.activity) {
                slowBlinkT = 0
                slowBlinkCooldown = .random(in: 14...40)
            } else {
                slowBlinkCooldown = 1
            }
        }
        if slowBlinkT >= 0 {
            slowBlinkT += dt
            let k = slowBlinkT
            anim.blink = k < 0.5 ? sin(k / 0.5 * .pi / 2) : k < 1.0 ? 1 : k < 1.7 ? cos((k - 1.0) / 0.7 * .pi / 2) : 0
            if k >= 1.7 {
                slowBlinkT = -1
                anim.blink = 0
                if Bool.random() { spawn(.heart) }
            }
        }

        // Blep: manchmal bleibt die Zungenspitze draussen
        blepT -= dt
        let calm = [.idle, .lounge, .doze, .sleep, .hide].contains(behavior.activity) && pose.yawn < 0.1
        if blepT <= 0 {
            blepOn = !blepOn && calm && CGFloat.random(in: 0...1) < 0.35
            blepT = blepOn ? .random(in: 4...9) : .random(in: 30...90)
        }
        anim.blep = approach(anim.blep, blepOn && calm ? 1 : 0, speed: 6, dt: dt)

        // Blinzeln (manchmal doppelt)
        nextBlink -= dt
        if nextBlink <= 0 && blinkT < 0 && slowBlinkT < 0 {
            blinkT = 0
            nextBlink = CGFloat.random(in: 0...1) < 0.2 ? 0.35 : .random(in: 2.2...6.5)
        }
        if blinkT >= 0 {
            blinkT += dt
            let d: CGFloat = 0.16
            anim.blink = blinkT < d ? sin(blinkT / d * .pi) : 0
            if blinkT >= d { blinkT = -1; anim.blink = 0 }
        }

        // Ohrenzucken
        nextEarTwitch -= dt
        if nextEarTwitch <= 0 && earT < 0 {
            triggerEarTwitch()
            nextEarTwitch = .random(in: 3...11)
        }
        if earT >= 0 {
            earT += dt
            let v = sin(earT * 38) * 0.3 * exp(-earT * 7)
            if earSide > 0 { anim.earR = v } else { anim.earL = v }
            if earT > 0.7 { earT = -1; anim.earL = 0; anim.earR = 0 }
        }
    }

    private func triggerEarTwitch() {
        earT = 0
        earSide = Bool.random() ? 1 : -1
    }

    // MARK: - Effekte

    private func spawn(_ e: Effect) {
        let f = cat.facing
        switch e {
        case .earTwitch:
            triggerEarTwitch()
        case .z:
            particles.append(Particle(kind: .z, p: P(f * 34, 40), v: P(f * 6, 13), life: 3.2, size: .random(in: 10...14)))
        case .yawn:
            sound.yawn()
        case .startle:
            sound.squeak()
            particles.append(Particle(kind: .text("!", bubble: false), p: P(f * 30, 92), v: P(0, 18), life: 1.0, size: 16))
        case .gift:
            for _ in 0..<3 { spawn(.heart) }
        case .sniff:
            particles.append(Particle(kind: .text(tr("sniff", "schnupper"), bubble: false), p: P(f * 44, 62 + .random(in: -4...4)),
                                      v: P(f * 6, 9), life: 1.2, size: 8))
        case .heart:
            // am Valentinstag gleich doppelt
            for _ in 0..<(holiday == .valentine ? 2 : 1) {
                particles.append(Particle(kind: .heart, p: P(f * 8 + .random(in: -14...14), 84),
                                          v: P(.random(in: -8...8), 22), life: 1.6, size: .random(in: 8...12)))
            }
            if holiday == .fasnacht && CGFloat.random(in: 0...1) < 0.4 { confetti() }
        case .meow:
            sound.meow()
            let text = (L10n.lang == .en ? ["Meow!", "Mew?", "Meeow!", "Mrrow"] : ["Miau!", "Mau?", "Miiau!", "Mrrau"]).randomElement()!
            particles.removeAll { if case .text(_, true) = $0.kind { return true }; return false }
            particles.append(Particle(kind: .text(text, bubble: true), p: P(f * 34, 104), v: P(0, 4), life: 2.0, size: 11))
        case .purr:
            particles.append(Particle(kind: .text("prrr", bubble: false), p: P(-f * 26 + .random(in: -6...6), 78),
                                      v: P(-f * 5, 10), life: 1.8, size: 9))
        }
    }

    /// Eine Handvoll Konfetti über Büsi
    private func confetti() {
        for _ in 0..<12 {
            particles.append(Particle(kind: .confetti(Int.random(in: 0..<6)), p: P(.random(in: -40...40), .random(in: 100...125)),
                                      v: P(.random(in: -14...14), .random(in: -40 ... -22)), life: .random(in: 1.8...2.8), size: .random(in: 3...4.5)))
        }
    }

    /// Ab und zu, wenn sie wach ist: Konfetti an der Fasnacht, ein Herzchen am Valentinstag.
    private func updateFestive() {
        // Im Winter rieseln beim Flockenfangen ein paar weitere Flocken mit
        if season == .winter, behavior.activity == .butterfly, CGFloat.random(in: 0...1) < 0.06 {
            particles.append(Particle(kind: .flake, p: P(.random(in: -80...80), 140), v: P(.random(in: -6...6), .random(in: -26 ... -16)),
                                      life: .random(in: 4...6), size: .random(in: 5...8)))
        }
        let now = CACurrentMediaTime()
        guard now > nextFestive else { return }
        nextFestive = now + .random(in: 45...150)
        guard !isHidden, !behavior.isAsleep, !behavior.isBusy else { return }
        switch holiday {
        case .fasnacht: confetti(); spawn(.earTwitch)
        case .valentine: spawn(.heart)
        default: break
        }
    }

    /// Glöggli: klingelt leise beim Landen und ab und zu beim Laufen (nur mit Tönen)
    private var lastBellStep = 0
    private var lastActivity: BehaviorEngine.Activity = .idle
    private func updateBell() {
        let a = behavior.activity
        defer { lastActivity = a }
        guard Settings.collar == .bell, Settings.soundEnabled, !isHidden, anim.hat != .santa else { return }
        if lastActivity == .jump && a != .jump { sound.bell(volume: 0.55) }
        let step = Int(anim.walkPhase / .pi)
        if step != lastBellStep {
            lastBellStep = step
            if (a == .walk || a == .run) && CGFloat.random(in: 0...1) < (a == .run ? 0.5 : 0.18) { sound.bell(volume: 0.3) }
        }
    }

    private func updateSounds() {
        let a = behavior.activity
        sound.setPurring(a == .petted || a == .purr || a == .rub || a == .knead, volume: 0.9)
    }

    private func updateParticles(dt: CGFloat) {
        guard !particles.isEmpty else { return }
        for i in particles.indices {
            particles[i].age += dt
            particles[i].p.x += particles[i].v.x * dt + sin(particles[i].age * 3) * 0.15
            particles[i].p.y += particles[i].v.y * dt
        }
        particles.removeAll { $0.age >= $0.life }
    }

    // MARK: - Rendering

    func render(in ctx: CGContext, bounds: NSRect) {
        ctx.clear(bounds)
        ctx.saveGState()
        // Das Fenster steht auf ganzen Punkten – den Rest hier ausgleichen, sonst wackelt sie um einen Punkt
        ctx.translateBy(x: bounds.midX + subpixel.x, y: Self.groundOffset * scale + subpixel.y)
        ctx.scaleBy(x: scale, y: scale)

        ctx.saveGState()
        var f = anim.facing
        if abs(f) < 0.12 { f = f < 0 ? -0.12 : 0.12 }
        ctx.scaleBy(x: f, y: 1)
        CatRenderer.draw(ctx, pose: pose, anim: anim)
        ctx.restoreGState()

        // In der Schachtel: Vorderwand vor Büsi
        if behavior.inBox, DesktopItem.walledKinds.contains(behavior.nestKind), let b = items.item(behavior.nestKind) {
            ctx.saveGState()
            ctx.translateBy(x: (b.x - cat.x) / scale, y: (b.y - cat.y) / scale)
            switch b.kind {
            case .bag: ItemRenderer.drawBag(ctx, front: true, back: false)
            case .pumpkin: ItemRenderer.drawPumpkin(ctx, front: true, back: false)
            default: ItemRenderer.drawBox(ctx, front: true, back: false)
            }
            ctx.restoreGState()
        }

        if let b = behavior.butterfly {
            CatRenderer.drawVisitor(ctx, season: season, at: b.pos, time: anim.time, alpha: b.alpha)
        }

        for pt in particles {
            let k = pt.age / pt.life
            let alpha = k < 0.15 ? k / 0.15 : 1 - (k - 0.15) / 0.85
            switch pt.kind {
            case .heart:
                CatRenderer.drawHeart(ctx, at: pt.p, size: pt.size * (0.7 + 0.3 * min(1, k * 4)), alpha: alpha)
            case .z:
                CatRenderer.drawZ(ctx, at: pt.p, size: pt.size * (0.8 + 0.4 * k), alpha: alpha * 0.85)
            case let .confetti(c):
                let (col, _, _) = ItemRenderer.toyColors(c)
                ctx.saveGState()
                ctx.translateBy(x: pt.p.x, y: pt.p.y)
                ctx.rotate(by: pt.age * (c % 2 == 0 ? 6 : -5) + CGFloat(c))
                ctx.scaleBy(x: 1, y: abs(sin(pt.age * 7 + CGFloat(c))) * 0.8 + 0.2)
                ctx.setFillColor(col.copy(alpha: min(1, (1 - k) * 3))!)
                ctx.fill(CGRect(x: -pt.size / 2, y: -pt.size * 0.3, width: pt.size, height: pt.size * 0.6))
                ctx.restoreGState()
            case .flake:
                CatRenderer.drawSnowflake(ctx, at: pt.p, size: pt.size, angle: pt.age * 0.8, alpha: min(1, (1 - k) * 3) * 0.9)
            case let .text(s, bubble):
                let a = bubble ? min(1, (1 - k) * 4) * min(1, k * 10) : alpha * 0.8
                CatRenderer.drawText(ctx, s, at: pt.p, size: pt.size, alpha: a, bubble: bubble)
            }
        }
        ctx.restoreGState()
    }

    private func positionWindow() {
        let w = Self.canvas.width * scale
        let exact = NSPoint(x: cat.x - w / 2, y: cat.y - Self.groundOffset * scale)
        // Kleine Hysterese: erst bei mehr als einem Punkt Abweichung verschieben (kein Pendeln an der Rundungsgrenze)
        var origin = lastOrigin
        if abs(exact.x - lastOrigin.x) > 1 || abs(exact.y - lastOrigin.y) > 1 {
            origin = NSPoint(x: exact.x.rounded(), y: exact.y.rounded())
        }
        subpixel = P(exact.x - origin.x, exact.y - origin.y)
        if origin != lastOrigin {
            panel.setFrameOrigin(origin)
            lastOrigin = origin
        }
    }

    // MARK: - Umgebung

    private var cachedHour = Calendar.current.component(.hour, from: Date())
    private var hourCheckedAt: CFTimeInterval = 0

    private var homeScreen: NSScreen? {
        let all = NSScreen.screens
        if homeIndex >= all.count { homeIndex = 0 }
        return all.isEmpty ? nil : all[homeIndex]
    }

    /// Fenster – und das Dock als Stufe
    private func allPlatforms() -> [Platform] {
        var out = world.platforms
        if let hs = homeScreen, let d = DesktopWorld.dockPlatform(hs) { out.append(d) }
        // Liegebrett des Katzenbaums – fährt mit, wenn du den Baum verschiebst
        if let t = items?.item(.tree) {   // items gibt es erst nach dem Start
            let half = DesktopItem.treeHalf * scale
            out.append(Platform(id: DesktopWorld.treeID, isFront: false, minX: t.x - half, maxX: t.x + half,
                                y: t.y + DesktopItem.treeTop * scale, anchorX: t.x))
        }
        return out
    }

    /// Bereich hinter dem Dock (dort keine Sachen hinstellen – man sähe sie nicht)
    private var dockSpan: ClosedRange<CGFloat>?

    private func offDock(_ x: CGFloat, half: CGFloat, _ env: Environment) -> CGFloat {
        guard let d = dockSpan, x + half > d.lowerBound, x - half < d.upperBound else { return x }
        let left = d.lowerBound - half, right = d.upperBound + half
        let pickLeft = (x - left < right - x && left > env.floorMinX) || right > env.floorMaxX
        return clamp(pickLeft ? left : right, env.floorMinX, env.floorMaxX)
    }

    private func platform(_ id: Int, in list: [Platform]) -> Platform? {
        list.filter { $0.id == id }.min { dist($0) < dist($1) }
    }

    private func dist(_ p: Platform) -> CGFloat { max(p.minX - cat.x, 0, cat.x - p.maxX) }

    func environment() -> Environment {
        let screens = NSScreen.screens
        let vf = homeScreen.map { DesktopWorld.floorFrame($0) } ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let s = scale
        let margin = 40 * s
        let anyInput = CGEventType(rawValue: ~0) ?? .mouseMoved
        let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput)
        let now = CACurrentMediaTime()
        if now - hourCheckedAt > 30 {
            cachedHour = Calendar.current.component(.hour, from: Date())
            hourCheckedAt = now
            refreshCalendar()
        }
        let mouse = NSEvent.mouseLocation
        var env = Environment(minX: vf.minX + margin,
                              maxX: vf.maxX - margin,
                              screenMinX: vf.minX,
                              screenMaxX: vf.maxX,
                              groundY: vf.minY,
                              mouse: mouse,
                              userIdle: idle,
                              hour: cachedHour,
                              scale: s)
        env.floorY = vf.minY
        env.floorMinX = env.minX
        env.floorMaxX = env.maxX
        let platforms = allPlatforms()
        env.platforms = platforms.filter { $0.maxX > vf.minX && $0.minX < vf.maxX && $0.y > vf.minY && $0.y < vf.maxY }
        env.hideSpots = world.hideSpots.filter { $0.edgeX > vf.minX && $0.edgeX < vf.maxX }
        if let d = platforms.first(where: { $0.id == DesktopWorld.dockID }) {
            dockSpan = (d.minX - 20 * s)...(d.maxX + 20 * s)
        } else {
            dockSpan = nil
        }
        env.screens = screens.map { $0.visibleFrame }
        env.home = homeIndex
        env.canTravel = Settings.screenID == nil
        env.mouseScreen = screens.firstIndex { $0.frame.contains(mouse) }
        env.laser = laser.point
        env.laserName = laser.name
        env.season = season
        env.birthday = birthday
        env.holiday = holiday

        if let sid = cat.surfaceID, platform(sid, in: platforms) == nil {
            // Fläche gerade verschwunden (z. B. beim Landen): nicht auf den Boden springen – gleich fällt sie
            env.surface = .window
            env.groundY = cat.y
        } else if let sid = cat.surfaceID, let pl = platform(sid, in: platforms) {
            env.surface = .window
            env.onWidget = pl.isWidget
            env.groundY = pl.y
            let inset = 22 * s
            if pl.maxX - pl.minX > 2 * inset {
                env.minX = pl.minX + inset
                env.maxX = pl.maxX - inset
            } else {
                env.minX = (pl.minX + pl.maxX) / 2
                env.maxX = env.minX
            }
        }
        return env
    }

    /// Fährt mit, wenn das Fenster verschoben wird; fällt, wenn es verschwindet.
    private func updateRide(dt: CGFloat) {
        guard let sid = cat.surfaceID else { ride = nil; lostTimer = 0; return }
        if behavior.isBusy { return }
        let cands = allPlatforms().filter { $0.id == sid }
        guard let first = cands.first else { loseSurface(); return }
        if let r = ride, r.id == sid, first.anchorX != r.anchorX {
            cat.x += first.anchorX - r.anchorX
        }
        ride = (sid, first.anchorX)
        // Fenster samt Büsi auf einen anderen Bildschirm gezogen?
        if let vf = homeScreen.map({ DesktopWorld.floorFrame($0) }), cat.x < vf.minX || cat.x > vf.maxX {
            if Settings.screenID == nil, let s = DesktopWorld.screen(at: P(cat.x, cat.y + 20)),
               let i = NSScreen.screens.firstIndex(of: s) {
                homeIndex = i                       // fährt mit
            } else {
                cat.x = clamp(cat.x, vf.minX + 40 * scale, vf.maxX - 40 * scale)
                loseSurface()                       // bleibt auf ihrem Bildschirm: springt ab
                return
            }
        }
        let tol = 14 * scale
        if cands.contains(where: { cat.x >= $0.minX - tol && cat.x <= $0.maxX + tol }) {
            lostTimer = 0
        } else {
            lostTimer += dt                // z. B. ein anderes Fenster liegt jetzt davor
            if lostTimer > 0.35 { loseSurface() }
        }
    }

    private func loseSurface() {
        ride = nil
        lostTimer = 0
        behavior.surfaceLost()
    }

    /// Am Bildschirmrand angekommen → auf dem anderen Bildschirm hereinspazieren.
    private func teleport(to idx: Int) {
        let screens = NSScreen.screens
        guard idx < screens.count else { behavior.enteredScreen(env: environment()); return }
        let fromMid = homeScreen?.frame.midX ?? 0
        homeIndex = idx
        let vf = DesktopWorld.floorFrame(screens[idx])
        let fromLeft = vf.midX >= fromMid
        cat.x = fromLeft ? vf.minX - 70 * scale : vf.maxX + 70 * scale
        cat.y = vf.minY
        cat.surfaceID = nil
        panel.alphaValue = 0
        lastOrigin = NSPoint(x: -99999, y: -99999)
        positionWindow()
        behavior.enteredScreen(env: environment())
    }

    /// Ausserhalb des eigenen Bildschirms unsichtbar (sonst schwebt sie auf dem Nachbarbildschirm).
    private func updateAlpha(dt: CGFloat) {
        guard let vf = homeScreen.map({ DesktopWorld.floorFrame($0) }) else { return }
        let outside = max(vf.minX - cat.x, cat.x - vf.maxX, 0)
        let want: CGFloat = (behavior.activity == .held || outside < 20 * scale) ? 1 : 0
        let cur = panel.alphaValue
        guard abs(cur - want) > 0.001 else { return }
        let next = approach(cur, want, speed: 12, dt: dt)
        panel.alphaValue = abs(next - want) < 0.02 ? want : next
    }

    /// Jahreszeit, Mützen und Jahrestage
    private func refreshCalendar() {
        let now = Date()
        season = Calendarium.season(now)
        birthday = Calendarium.isBirthday(adopted: cat.adoptedAt, now)
        holiday = Calendarium.holiday(now)
        hat = currentHat(now)
        if birthday { cat.remember(.firstBirthday) }
        if cat.daysTogether >= 8 {
            cat.remember(.firstWeek, date: Calendar.current.date(byAdding: .day, value: 7, to: cat.adoptedAt))
        }
    }

    // MARK: - Interaktion

    func pet() { behavior.pet(env: environment()) }

    func beginHold(mouse: NSPoint) {
        grabOffset = P(mouse.x - cat.x, mouse.y - cat.y)
        behavior.beginHold()
    }

    func dragHold(mouse: NSPoint) {
        cat.x = mouse.x - grabOffset.x
        cat.y = mouse.y - grabOffset.y - 16 * scale * pose.held
        positionWindow()
    }

    func endHold() {
        if let s = DesktopWorld.screen(at: P(cat.x, cat.y + 20)), let i = NSScreen.screens.firstIndex(of: s) { homeIndex = i }
        behavior.endHold()
    }

    // MARK: - Bildschirme

    static func displayID(_ s: NSScreen) -> Int {
        (s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.intValue ?? 0
    }

    /// Index des gewählten Bildschirms (nil = alle oder nicht angeschlossen)
    static var chosenScreenIndex: Int? {
        guard let id = Settings.screenID else { return nil }
        return NSScreen.screens.firstIndex { displayID($0) == id }
    }

    /// Auf einem Bildschirm bleiben (nil = überall herumwandern).
    func chooseScreen(_ id: Int?) {
        Settings.screenID = id
        guard let i = Self.chosenScreenIndex, i != homeIndex, !isHidden else { return }
        // spaziert auf dem gewählten Bildschirm herein
        cat.surfaceID = nil
        behavior.reset()
        teleport(to: i)
    }

    func call() {
        appear()
        behavior.call(env: environment())
    }

    /// Futternapf hinstellen (vor Büsi) oder auffüllen. Leer gefressen verschwindet er wieder.
    func feed() {
        appear()
        let env = environment()
        items.feed(nearX: placementX(env), groundY: env.floorY)
    }

    /// Jedes Mal etwas anderes – eines von neun Spielzeugen.
    func play() {
        appear()
        let env = environment()
        laser.setOn(false)
        for t in items.toys { items.vanish(t) }
        // Nie dasselbe wie die letzten paar Male – und ab und zu zwei Sachen auf einmal
        let all = DesktopItem.toyKinds.map(\.rawValue) + ["laser", "wand", "butterfly"]
        let toy = all.filter { !recentToys.contains($0) }.randomElement()!
        recentToys = Array((recentToys + [toy]).suffix(4))
        switch toy {
        case "laser": laser.setOn(true, style: .dot)
        case "wand": laser.setOn(true, style: .wand)
        case "butterfly": behavior.butterflyRequested(env: env)
        default:
            let kind = DesktopItem.Kind(rawValue: toy) ?? .yarn
            items.place(kind, nearX: placementX(env), groundY: env.floorY)
            if CGFloat.random(in: 0...1) < 0.15, let extra = DesktopItem.toyKinds.filter({ $0 != kind }).randomElement() {
                items.place(extra, nearX: clamp(placementX(env) + .random(in: -120...120), env.floorMinX, env.floorMaxX), groundY: env.floorY)
            }
            behavior.playRequested(env: env)
        }
    }

    /// Ab und zu steht einfach etwas da – Karton, Tüte, Kissen oder Katzenbaum – und irgendwann ist es wieder weg.
    private func updateSurprise() {
        let now = Date()
        if let until = boxUntil {
            if items.furniture == nil {
                boxUntil = nil                      // weggeräumt
            } else if now > until && !behavior.inBox && cat.surfaceID != DesktopWorld.treeID {
                if let f = items.furniture { items.vanish(f) }
                boxUntil = nil
                nextBoxCheck = now.addingTimeInterval(.random(in: 1800...5400))
            }
        } else if now > nextBoxCheck {
            nextBoxCheck = now.addingTimeInterval(300)
            if !isHidden && CGFloat.random(in: 0...1) < 0.07 { spawnBox() }
        }
    }

    /// Was diesmal kommt: meist der Karton, sonst abwechselnd – nie zweimal hintereinander dasselbe.
    private func pickFurniture() -> DesktopItem.Kind {
        let d = Calendar.current.dateComponents([.month, .day, .hour], from: Date())
        let (m, day, h) = (d.month ?? 0, d.day ?? 0, d.hour ?? 12)
        let halloween = (m == 10 && day >= 15) || (m == 11 && day <= 2)
        let advent = m == 12 && day <= 26
        let w: [(DesktopItem.Kind, CGFloat)] = [(.box, 0.35), (.bag, 0.25), (.cushion, 0.2), (.tree, 0.2),
                                                (.sunbeam, (9..<17).contains(h) ? 0.25 : 0),     // nur tagsüber
                                                (.pumpkin, halloween ? 0.8 : 0), (.fir, advent ? 0.8 : 0)]
            .filter { $0.0 != lastFurniture && $0.1 > 0 }
        var r = CGFloat.random(in: 0..<w.reduce(0) { $0 + $1.1 })
        for (k, x) in w { if r < x { return k }; r -= x }
        return w[0].0
    }

    private func spawnBox(_ forced: DesktopItem.Kind? = nil) {
        guard items.furniture == nil else { return }
        let kind = forced ?? pickFurniture()
        let env = environment()
        let half = DesktopItem.canvas(kind).width / 2 * scale
        let lo = env.floorMinX + half, hi = env.floorMaxX - half
        guard lo < hi else { return }
        // ein freier Platz, nicht direkt auf Büsi oder den anderen Sachen
        // kein freier Platz → diesmal eben nichts (sonst stünde es z. B. halb am Dock)
        let found = (0..<12).lazy.map { _ in CGFloat.random(in: lo...hi) }.first { x in
            abs(x - self.cat.x) > 120 * self.scale
                && self.offDock(x, half: half, env) == x
                && !self.items.items.contains { abs($0.x - x) < half + DesktopItem.canvas($0.kind).width / 2 * self.scale }
        }
        guard let x = found else { return }
        let placed = items.place(kind, nearX: x, groundY: env.floorY)
        // Sonnenfleck wandert vom Dock weg (gerade = nach rechts, ungerade = nach links)
        if kind == .sunbeam, let it = placed, let d = dockSpan { it.amount = x < d.lowerBound ? 1 : 0 }
        lastFurniture = kind
        boxUntil = Date().addingTimeInterval(.random(in: 2700...7200))
        behavior.furnitureAppeared(kind, env: environment())
    }

    private func placementX(_ env: Environment) -> CGFloat {
        var x = cat.x + cat.facing * 120 * scale
        if x < env.floorMinX || x > env.floorMaxX { x = cat.x - cat.facing * 120 * scale }
        x = offDock(clamp(x, env.floorMinX, env.floorMaxX), half: 30 * scale, env)
        // nicht auf Karton, Tüte, Kissen oder Katzenbaum stellen
        if let f = items.furniture {
            let reach = (DesktopItem.footprint(f.kind) + 34) * scale
            if abs(f.x - x) < reach {
                let side: CGFloat = x >= f.x ? 1 : -1
                var nx = f.x + side * reach
                if nx < env.floorMinX || nx > env.floorMaxX { nx = f.x - side * reach }
                if nx >= env.floorMinX && nx <= env.floorMaxX { x = offDock(nx, half: 30 * scale, env) }
            }
        }
        return x
    }

    func sendToSleep() { behavior.sendToSleep(env: environment()) }

    private func partyKey(_ d: Date = Date()) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
        return "party-\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }

    /// Weihnachtsmütze: eigene Wahl fürs laufende Jahr, sonst von selbst in der Weihnachtszeit.
    func santaOn(_ d: Date = Date()) -> Bool {
        let year = Calendar.current.component(.year, from: d)
        if Settings.santa == "on-\(year)" { return true }
        if Settings.santa == "off-\(year)" { return false }
        return Calendarium.isChristmas(d)
    }

    /// Partyhut (Geburtstag, Silvester) kommt von selbst; sonst die Weihnachtsmütze, falls gewählt.
    private func currentHat(_ d: Date = Date()) -> Hat {
        if partyDay(d) && Settings.hatOff != partyKey(d) { return .party }
        if let h = Calendarium.holiday(d), let hh = h.hat, Settings.holidayOff != holidayKey(h, d) { return hh }
        return santaOn(d) ? .santa : .none
    }

    /// Heutiger Feiertag mit eigenem Accessoire (für das Menü)
    var holidayToday: Holiday? { Calendarium.holiday().flatMap { $0.hat == nil ? nil : $0 } }
    var wearsHoliday: Bool { holidayToday?.hat == hat && hat != .none }
    private func holidayKey(_ h: Holiday, _ d: Date = Date()) -> String { "\(h.rawValue)-\(Calendar.current.component(.year, from: d))" }

    func toggleHoliday() {
        guard let h = holidayToday else { return }
        Settings.holidayOff = wearsHoliday ? holidayKey(h) : nil
        refreshCalendar()
        dressed(on: wearsHoliday)
    }
    func partyDay(_ d: Date = Date()) -> Bool { Calendarium.hat(adopted: cat.adoptedAt, d) == .party }
    var wearsParty: Bool { hat == .party }

    /// Anderes Fell – sie schüttelt sich kurz und freut sich.
    func setCoat(_ v: CoatVariant) {
        guard v != cat.coat else { return }
        cat.coat = v
        spawn(.earTwitch)
        spawn(.heart)
        save()
    }

    /// Accessoires an/aus – sie schüttelt kurz die Ohren und freut sich übers Neue.
    func setCollar(_ c: CollarStyle) {
        guard c != Settings.collar else { return }
        Settings.collar = c
        dressed(on: c != .none)
        if c == .bell { sound.bell() }
    }


    func toggleSanta() {
        let on = !santaOn()
        Settings.santa = "\(on ? "on" : "off")-\(Calendar.current.component(.year, from: Date()))"
        if on && partyDay() { Settings.hatOff = partyKey() }   // an Partytagen: Weihnachtsmütze statt Partyhut
        refreshCalendar()
        dressed(on: on)
    }

    func toggleParty() {
        Settings.hatOff = wearsParty ? partyKey() : nil   // Partyhut geht vor der Weihnachtsmütze
        refreshCalendar()
        dressed(on: wearsParty)
    }

    private func dressed(on: Bool) {
        spawn(.earTwitch)
        if on { spawn(.heart) }
    }

    /// Rechtsklick auf Büsi: dasselbe Menü wie in der Menüleiste
    var makeMenu: (() -> NSMenu)?
    func contextMenu() -> NSMenu? { makeMenu?() }

    var isAsleep: Bool { behavior.isAsleep }
    func wake() { behavior.wake() }

    // MARK: - Status (für die Menüleiste)

    var activityText: String {
        let n = cat.name
        switch behavior.activity {
        case .sleep: return tr("\(n) is asleep 💤", "\(n) schläft 💤")
        case .doze: return tr("\(n) is dozing …", "\(n) döst …")
        case .walk: return tr("\(n) is strolling", "\(n) spaziert herum")
        case .run: return tr("\(n) has the zoomies!", "\(n) hat die Zoomies!")
        case .petted, .purr: return tr("\(n) is purring", "\(n) schnurrt")
        case .wake: return tr("\(n) is waking up", "\(n) wacht auf")
        case .held, .falling: return tr("\(n) is being carried", "\(n) wird getragen")
        case .eat: return tr("\(n) is eating", "\(n) frisst")
        case .play: return tr("\(n) is playing", "\(n) spielt")
        case .meow: return tr("\(n) is meowing", "\(n) miaut")
        case .idle: return tr("\(n) is looking around", "\(n) schaut sich um")
        case .groom: return tr("\(n) is grooming", "\(n) putzt sich")
        case .lounge: return tr("\(n) is lazing about", "\(n) faulenzt")
        case .tailChase: return tr("\(n) is chasing her tail", "\(n) jagt ihren Schwanz")
        case .butterfly:
            switch season {
            case .autumn: return tr("\(n) is chasing a leaf", "\(n) jagt ein Blatt")
            case .winter: return tr("\(n) is catching snowflakes", "\(n) fängt Schneeflocken")
            default: return tr("\(n) is chasing a butterfly", "\(n) jagt einen Schmetterling")
            }
        case .startle: return tr("\(n) got a fright!", "\(n) hat sich erschreckt!")
        case .hide, .peek, .duck: return tr("\(n) is hiding", "\(n) versteckt sich")
        case .gift: return tr("\(n) brings you something", "\(n) bringt dir etwas")
        case .jump: return tr("\(n) is jumping", "\(n) springt")
        case .sniff: return tr("\(n) is sniffing the pointer", "\(n) schnuppert am Mauszeiger")
        case .laser: return laser.style == .dot ? tr("\(n) is chasing the laser dot", "\(n) jagt den Laserpunkt") : tr("\(n) is catching the feather", "\(n) fängt die Feder")
        case .knead: return tr("\(n) is making biscuits", "\(n) tretelt")
        case .rub: return tr("\(n) is cuddling your pointer", "\(n) schmust mit deinem Mauszeiger")
        case .climbWall: return tr("\(n) is climbing up", "\(n) klettert hoch")
        case .scratch: return tr("\(n) is sharpening her claws", "\(n) wetzt die Krallen")
        }
    }

    // MARK: - Sichtbarkeit & System

    /// Wer sie ruft, füttert oder mit ihr spielt, holt sie auch zurück.
    private func appear() { if isHidden { setHidden(false) } }

    func setHidden(_ hidden: Bool) {
        isHidden = hidden
        if hidden {
            panel.orderOut(nil)
            items.setHidden(true)
            laser.setOn(false)
            stopTimer()
            sound.stopAll()
        } else {
            cat.surfaceID = nil
            let env = environment()
            cat.x = clamp(cat.x, env.minX, env.maxX)
            cat.y = env.groundY
            panel.orderFrontRegardless()
            items.setHidden(false)
            if !isPaused { startTimer() }
        }
    }

    func pause() {
        isPaused = true
        laser.setOn(false)
        stopTimer()
        sound.stopAll()
        save()
    }

    func resume(greet: Bool) {
        isPaused = false
        if !isHidden { startTimer() }
        if greet { behavior.greet(env: environment()) }
    }

    /// Monitore, Auflösung oder Dock geändert (z. B. ein App-Symbol mehr im Dock).
    func screensChanged() {
        let oldHome = homeIndex
        if homeIndex >= NSScreen.screens.count { homeIndex = 0 }
        if let i = Self.chosenScreenIndex { homeIndex = i }
        // Auf einem Fenster oder dem Dock bleibt sie sitzen – verschwindet es, fällt sie (updateRide).
        if homeIndex != oldHome || behavior.isBusy { cat.surfaceID = nil }
        world.refresh(interval: 0, scale: scale, force: true)
        let env = environment()
        if cat.surfaceID == nil {
            cat.x = clamp(cat.x, env.minX, env.maxX)
            cat.y = env.groundY
        }
        items.screensChanged()
        lastOrigin = NSPoint(x: -99999, y: -99999)
        positionWindow()
    }
}

/// NSMenuItem mit Closure statt Target/Selector.
/// Bildschirmtakt: CVDisplayLink meldet jeden Bildwechsel; auf dem Hauptthread zusammengefasst
/// (verpasste Meldungen stauen sich nicht).
final class VSync {
    private var link: CVDisplayLink?
    private let source = DispatchSource.makeUserDataAddSource(queue: .main)

    init?(display: Int?, onFrame: @escaping (Double) -> Void) {
        var l: CVDisplayLink?
        guard CVDisplayLinkCreateWithActiveCGDisplays(&l) == kCVReturnSuccess, let link = l else { return nil }
        if let d = display { CVDisplayLinkSetCurrentCGDisplay(link, CGDirectDisplayID(d)) }
        self.link = link
        let period = CVDisplayLinkGetActualOutputVideoRefreshPeriod(link)
        let p = period > 0 ? period : 1.0 / 60
        source.setEventHandler { onFrame(p) }
        source.resume()
        let src = source
        CVDisplayLinkSetOutputHandler(link) { _, _, _, _, _ in
            src.add(data: 1)
            return kCVReturnSuccess
        }
        CVDisplayLinkStart(link)
    }

    func stop() {
        if let l = link { CVDisplayLinkStop(l) }
        link = nil
        source.cancel()
    }
    deinit { stop() }
}

final class ActionItem: NSMenuItem {
    private let handler: () -> Void

    init(_ title: String, handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(fire), keyEquivalent: "")
        target = self
    }

    required init(coder: NSCoder) { fatalError() }

    @objc private func fire() { handler() }
}
