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
    /// Wann der Karton wieder verschwindet bzw. wann wieder einer auftauchen darf
    private var boxUntil: Date?
    private var nextBoxCheck = Date().addingTimeInterval(.random(in: 300...900))
    /// Zuletzt gewähltes Spielzeug (Spielen bringt jedes Mal etwas anderes)
    private var recentToys: [String] = []
    private var hat: Hat = .none
    private var season: Season = Calendarium.season()
    private var birthday = false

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

    enum ParticleKind { case heart, z, text(String, bubble: Bool) }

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
            if settling { want = 30 }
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
            if cmd == "newbox" { spawnBox() }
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
        updateSounds()
        items.update(dt: dt)
        items.bowlInFront = behavior.activity == .eat
        updateBox()
        positionWindow()
        updateAlpha(dt: dt)

        view.present()
        adaptFrameRate()
    }

    private func updateAnim(dt: CGFloat, env: Environment) {
        anim.time += dt

        // Laufzyklus
        let spd = behavior.speed
        anim.walkPhase += dt * spd / (spd > 90 ? 7.5 : 5.2)
        anim.groundLift = behavior.groundLift
        anim.hop = behavior.hop
        anim.airborne = behavior.airborne
        anim.hat = hat
        anim.collar = Settings.collar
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
            particles.append(Particle(kind: .text("schnupper", bubble: false), p: P(f * 44, 62 + .random(in: -4...4)),
                                      v: P(f * 6, 9), life: 1.2, size: 8))
        case .heart:
            particles.append(Particle(kind: .heart, p: P(f * 8 + .random(in: -14...14), 84),
                                      v: P(.random(in: -8...8), 22), life: 1.6, size: .random(in: 8...12)))
        case .meow:
            sound.meow()
            let text = ["Miau!", "Mau?", "Miiau!", "Mrrau"].randomElement()!
            particles.removeAll { if case .text(_, true) = $0.kind { return true }; return false }
            particles.append(Particle(kind: .text(text, bubble: true), p: P(f * 34, 104), v: P(0, 4), life: 2.0, size: 11))
        case .purr:
            particles.append(Particle(kind: .text("prrr", bubble: false), p: P(-f * 26 + .random(in: -6...6), 78),
                                      v: P(-f * 5, 10), life: 1.8, size: 9))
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
        if behavior.inBox, let b = items.item(.box) {
            ctx.saveGState()
            ctx.translateBy(x: (b.x - cat.x) / scale, y: (b.y - cat.y) / scale)
            ItemRenderer.drawBox(ctx, front: true, back: false)
            ctx.restoreGState()
        }

        if let b = behavior.butterfly {
            CatRenderer.drawButterfly(ctx, at: b.pos, time: anim.time, alpha: b.alpha)
        }

        for pt in particles {
            let k = pt.age / pt.life
            let alpha = k < 0.15 ? k / 0.15 : 1 - (k - 0.15) / 0.85
            switch pt.kind {
            case .heart:
                CatRenderer.drawHeart(ctx, at: pt.p, size: pt.size * (0.7 + 0.3 * min(1, k * 4)), alpha: alpha)
            case .z:
                CatRenderer.drawZ(ctx, at: pt.p, size: pt.size * (0.8 + 0.4 * k), alpha: alpha * 0.85)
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
        guard let hs = homeScreen, let d = DesktopWorld.dockPlatform(hs) else { return world.platforms }
        return world.platforms + [d]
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

        if let sid = cat.surfaceID, let pl = platform(sid, in: platforms) {
            env.surface = .window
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

    /// Ab und zu steht einfach ein Karton da – und irgendwann ist er wieder weg.
    private func updateBox() {
        let now = Date()
        if let until = boxUntil {
            if now > until && !behavior.inBox {
                if let b = items.item(.box) { items.vanish(b) }
                boxUntil = nil
                nextBoxCheck = now.addingTimeInterval(.random(in: 1800...5400))
            }
        } else if now > nextBoxCheck {
            nextBoxCheck = now.addingTimeInterval(300)
            if !isHidden && CGFloat.random(in: 0...1) < 0.07 { spawnBox() }
        }
    }

    private func spawnBox() {
        guard items.item(.box) == nil else { return }
        let env = environment()
        let half = DesktopItem.canvas(.box).width / 2 * scale
        let lo = env.floorMinX + half, hi = env.floorMaxX - half
        guard lo < hi else { return }
        // ein freier Platz, nicht direkt auf Büsi oder den anderen Sachen
        var x = CGFloat.random(in: lo...hi)
        for _ in 0..<12 {
            let free = abs(x - cat.x) > 120 * scale
                && offDock(x, half: half, env) == x
                && !items.items.contains { abs($0.x - x) < half + DesktopItem.canvas($0.kind).width / 2 * scale }
            if free { break }
            x = CGFloat.random(in: lo...hi)
        }
        items.place(.box, nearX: x, groundY: env.floorY)
        boxUntil = Date().addingTimeInterval(.random(in: 2700...7200))
        behavior.boxAppeared(env: environment())
    }

    private func placementX(_ env: Environment) -> CGFloat {
        var x = cat.x + cat.facing * 120 * scale
        if x < env.floorMinX || x > env.floorMaxX { x = cat.x - cat.facing * 120 * scale }
        return offDock(clamp(x, env.floorMinX, env.floorMaxX), half: 30 * scale, env)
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
        return santaOn(d) ? .santa : .none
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
    func toggleCollar() {
        Settings.collar.toggle()
        dressed(on: Settings.collar)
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
        case .sleep: return "\(n) schläft 💤"
        case .doze: return "\(n) döst …"
        case .walk: return "\(n) spaziert"
        case .run: return "\(n) hat die Zoomies!"
        case .petted, .purr: return "\(n) schnurrt"
        case .wake: return "\(n) wacht auf"
        case .held, .falling: return "\(n) wird getragen"
        case .eat: return "\(n) frisst"
        case .play: return "\(n) spielt"
        case .meow: return "\(n) miaut"
        case .idle: return "\(n) schaut sich um"
        case .groom: return "\(n) putzt sich"
        case .lounge: return "\(n) faulenzt"
        case .tailChase: return "\(n) jagt den eigenen Schwanz"
        case .butterfly: return "\(n) jagt einen Schmetterling"
        case .startle: return "\(n) hat sich erschreckt!"
        case .hide, .peek: return "\(n) versteckt sich"
        case .gift: return "\(n) bringt dir etwas"
        case .jump: return "\(n) springt"
        case .sniff: return "\(n) schnuppert am Mauszeiger"
        case .laser: return laser.style == .dot ? "\(n) jagt den Laserpunkt" : "\(n) fängt die Feder"
        case .knead: return "\(n) tritt Milchtritt"
        case .rub: return "\(n) schmust mit deinem Mauszeiger"
        case .climbWall: return "\(n) klettert hoch"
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
