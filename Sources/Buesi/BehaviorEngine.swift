import CoreGraphics
import Foundation

/// Was Büsi gerade von der Umgebung weiss.
struct Environment {
    enum Surface { case floor, window }

    var minX: CGFloat          // Laufbereich auf der aktuellen Fläche (mit Rand)
    var maxX: CGFloat
    var screenMinX: CGFloat    // echte Bildschirmkante
    var screenMaxX: CGFloat
    var groundY: CGFloat       // Höhe der aktuellen Fläche
    var mouse: CGPoint
    var userIdle: Double
    var hour: Int
    var scale: CGFloat

    var surface: Surface = .floor
    var floorY: CGFloat = 0    // Boden des aktuellen Bildschirms
    var floorMinX: CGFloat = 0
    var floorMaxX: CGFloat = 0
    var platforms: [Platform] = []
    var hideSpots: [HideSpot] = []
    var screens: [CGRect] = []  // sichtbare Bereiche aller Bildschirme
    var home = 0
    var mouseScreen: Int? = nil
    var canTravel = true        // darf auf andere Bildschirme wechseln
    var laser: CGPoint? = nil
    var laserName = "Laserpunkt"
    var season: Season = .winter
    var birthday = false

    var onFloor: Bool { surface == .floor }
}

enum Effect {
    case z
    case heart
    case earTwitch
    case meow
    case purr
    case yawn
    case startle
    case gift
    case sniff
}

/// Behavior Engine: entscheidet mit gewichtetem Zufall – abhängig von Bedürfnissen,
/// Persönlichkeit und Tageszeit –, was Büsi als Nächstes tut, und übersetzt die
/// Aktivität in eine Ziel-Pose und Bewegung.
final class BehaviorEngine {

    enum Activity: String {
        case idle, walk, run, doze, sleep, wake, petted, held, falling
        case eat, play, meow, purr, groom, lounge
        case tailChase, butterfly, startle, hide, gift
        case jump, peek, sniff, laser, knead, rub, climbWall
    }

    enum Purpose { case none, eat, play, user, hide, gift, zoom
        case climb, hop, wall, dockUp, dockDown, dockArrive, travel, enter, spot, sniff, peekIn, peekHide, peekDuck, peekOut, rub }
    enum Choice { case idle, walk, run, doze, sleep, eat, meow, play, purr, user, groom, lounge, special
        case climb, hop, descend, travel }
    enum Spot { case here, box, dock }
    enum SpotAction { case sleep, lounge }
    enum Slot: Int { case morning, forenoon, noon, afternoon, evening, night }

    var activity: Activity = .idle
    var target = Pose()
    var transitionSpeed: CGFloat = 5
    /// Laufgeschwindigkeit in Punkt/s (für die Beinanimation)
    var speed: CGFloat = 0
    var lookTarget = CGPoint.zero
    /// Erhöhung durch Katzenbett (Katzeneinheiten)
    var groundLift: CGFloat = 0
    /// Sprunghöhe (Katzeneinheiten)
    var hop: CGFloat = 0
    /// Schmetterling relativ zum Bodenpunkt (Katzeneinheiten, nicht gespiegelt) und Deckkraft
    var butterfly: (pos: CGPoint, alpha: CGFloat)?

    var onEffect: ((Effect) -> Void)?
    /// Büsi ist am Bildschirmrand angekommen und wechselt auf Bildschirm n
    var onTravel: ((Int) -> Void)?
    weak var world: CatWorld?

    /// Sitzt in der Kartonschachtel (Vorderwand wird über ihr gezeichnet)
    var inBox = false
    /// 0…1 in der Luft (Schatten ausblenden)
    var airborne: CGFloat = 0

    let cat: Cat
    var pers: Personality { cat.personality }
    var elapsed: CGFloat = 0
    var duration: CGFloat = 4
    var targetX: CGFloat = 0
    var purpose: Purpose = .none
    var wantSpeed: CGFloat = 0
    var watchingMouse = false
    var goSleepAfterDoze = false
    var walkToMouseAfterWake = false
    var nextLookChange: CGFloat = 0
    var nextTiltChange: CGFloat = 0
    var tilt: CGFloat = 0
    var zTimer: CGFloat = 0
    var heartTimer: CGFloat = 0
    var purrTimer: CGFloat = 0
    var batTimer: CGFloat = 0
    var crouchTimer: CGFloat = 0
    var flipTimer: CGFloat = 0
    var zoomLegs = 0
    var kicked = false
    var flag = false
    var startleCooldown: CGFloat = 0
    var lastUserIdle: Double = 0

    // Springen & Klettern
    var jumpFrom = CGPoint.zero
    var jumpTo = CGPoint.zero
    var jumpTargetID: Int?
    var jumpDur: CGFloat = 0.5
    var jumpApex: CGFloat = 20
    var afterLanding: ((Environment) -> Void)?
    var climbTarget: Platform?
    var hopTarget: (pl: Platform, landX: CGFloat)?
    var pendingWalk: (x: CGFloat, run: Bool, purpose: Purpose)?
    var dockDownThen: ((Environment) -> Void)?
    var dockArriveThen: ((Environment) -> Void)?
    var wallX: CGFloat = 0          // Fensterkante, an der sie hochklettert
    var wallDir: CGFloat = 1        // +1 = Fenster liegt rechts der Kante
    var climbPause: CGFloat = 0
    var hopT: CGFloat = -1
    // Unterwegs
    var travelTarget = 0
    var afterTravel: ((Environment) -> Void)?
    var afterEnter: ((Environment) -> Void)?
    var spotKind: Spot = .here
    var spotAction: SpotAction = .sleep
    var peekSpot: HideSpot?
    var peekRounds = 0          // wie oft sie noch hervorguckt
    var peekHidden = false      // ganz hinter dem Fenster
    var sleepAfterDuck = false
    var laserPounces = 0
    // Kleine Herzigkeiten
    var loafing = false          // Faulenzen als Brotlaib
    var bellyUp = false          // schläft auf dem Rücken
    var happyWalk = false        // Schwanz als Fragezeichen
    var rubCooldown: CGFloat = 20
    var sniffTimer: CGFloat = 0

    init(cat: Cat) { self.cat = cat }

    // MARK: - Welt-Helfer

    func onScreen(_ x: CGFloat, _ y: CGFloat, _ env: Environment) -> Bool {
        abs(y - env.groundY) < 4 && x > env.minX - 80 && x < env.maxX + 80
    }

    func food(_ env: Environment) -> (x: CGFloat, amount: CGFloat)? {
        guard let f = world?.foodBowl(), f.amount > 1, onScreen(f.x, f.y, env) else { return nil }
        return (f.x, f.amount)
    }

    func ball(_ env: Environment) -> (x: CGFloat, y: CGFloat, vx: CGFloat)? {
        guard env.onFloor, let b = world?.ball(near: cat.x), b.y >= env.groundY - 4, b.y < env.groundY + 500,
              b.x > env.minX - 80, b.x < env.maxX + 80 else { return nil }
        return b
    }

    /// Gegenstand auf dem Boden dieses Bildschirms
    func item(_ k: DesktopItem.Kind, _ env: Environment) -> CGFloat? {
        guard let p = world?.spot(k), abs(p.y - env.floorY) < 4,
              p.x > env.floorMinX - 80, p.x < env.floorMaxX + 80 else { return nil }
        return p.x
    }

    /// Erreichbare höhere Flächen
    func climbCandidates(_ env: Environment) -> [Platform] {
        let s = env.scale
        return env.platforms.filter { pl in
            pl.id != cat.surfaceID
                && pl.y - env.groundY > 40 * s
                && (pl.y - env.groundY < Self.maxJump * s || (env.onFloor && climbEdge(pl, env) != nil))
                && pl.maxX - 30 * s > env.minX - 40 * s && pl.minX + 30 * s < env.maxX + 40 * s
        }
    }

    /// So hoch springt sie aus dem Stand – höher wird geklettert.
    static let maxJump: CGFloat = 430

    /// Eine Seitenkante des Fensters, an der sie vom Boden aus hochklettern kann.
    func climbEdge(_ pl: Platform, _ env: Environment) -> (x: CGFloat, dir: CGFloat)? {
        let s = env.scale
        guard pl.winMaxX > pl.winMinX, pl.bottom - env.floorY < 140 * s else { return nil }
        var edges: [(CGFloat, CGFloat)] = []
        if abs(pl.minX - pl.winMinX) < 2, pl.winMinX - 50 * s > env.floorMinX - 30 * s { edges.append((pl.winMinX, 1)) }
        if abs(pl.maxX - pl.winMaxX) < 2, pl.winMaxX + 50 * s < env.floorMaxX + 30 * s { edges.append((pl.winMaxX, -1)) }
        // nie hinter dem Dock hochklettern
        if let d = dockPlatform(env) {
            let span = dockSpan(d, env)
            edges.removeAll { span.contains($0.0 - $0.1 * 45 * s) || span.contains($0.0) }
        }
        return edges.min { abs($0.0 - cat.x) < abs($1.0 - cat.x) }.map { (x: $0.0, dir: $0.1) }
    }

    func slot(_ h: Int) -> Slot {
        switch h {
        case 6..<9: return .morning
        case 9..<12: return .forenoon
        case 12..<14: return .noon
        case 14..<17: return .afternoon
        case 17..<22: return .evening
        default: return .night
        }
    }

    /// Tagesrhythmus: Multiplikator je Beschäftigung und Tageszeit.
    func dayFactor(_ c: Choice, _ s: Slot) -> CGFloat {
        //                         Morgen Vorm.  Mittag Nachm. Abend  Nacht
        let table: [Choice: [CGFloat]] = [
            .walk:    [1.2,   1.4,   0.7,   1.0,   1.2,   0.4],
            .run:     [0.8,   1.0,   0.5,   1.0,   1.6,   0.3],
            .doze:    [0.8,   0.8,   1.6,   1.0,   0.8,   1.8],
            .sleep:   [0.6,   0.7,   1.6,   0.9,   0.7,   2.6],
            .groom:   [1.2,   1.0,   1.8,   1.0,   1.0,   0.6],
            .play:    [0.9,   1.0,   0.6,   1.4,   1.6,   0.4],
            .meow:    [1.4,   1.0,   0.7,   1.0,   1.6,   0.4],
            .user:    [1.4,   1.0,   0.7,   1.0,   1.6,   0.4],
            .lounge:  [0.8,   0.9,   1.5,   1.2,   1.0,   1.0],
            .special: [0.9,   1.3,   0.6,   1.1,   1.4,   0.3],
        ]
        return table[c]?[s.rawValue] ?? 1
    }

    // MARK: - Zustandswechsel

    func start(_ a: Activity, duration d: CGFloat = 4) {
        activity = a
        elapsed = 0
        duration = d
        nextLookChange = 0
        nextTiltChange = CGFloat.random(in: 1...3)
        tilt = 0
        batTimer = 0
        crouchTimer = 0
        flipTimer = 0
        flag = false
        butterfly = nil
        if a != .walk && a != .run { purpose = .none; happyWalk = false }
        if a != .jump && a != .walk && a != .run { pendingWalk = nil; dockDownThen = nil }
        if a == .lounge { loafing = CGFloat.random(in: 0...1) < 0.5 }
        // Wenn sie dir richtig vertraut, schläft sie manchmal auf dem Rücken.
        if a == .sleep { bellyUp = !inBox && cat.affection > 45 && CGFloat.random(in: 0...1) < 0.3 }
        switch a {
        case .idle, .doze, .sleep, .wake, .petted, .meow, .purr, .groom, .lounge: break
        default: leaveBox()
        }
    }

    func leaveBox() {
        if inBox { inBox = false; hopT = 0 }
    }

    func startIdle(watch: Bool? = nil) {
        start(.idle, duration: .random(in: 3...8))
        if let w = watch { watchingMouse = w } else { watchingMouse = CGFloat.random(in: 0...1) < 0.3 + pers.affection * 0.3 }
    }

    func startWalk(to x: CGFloat, run: Bool, env: Environment, purpose p: Purpose = .none, unclamped: Bool = false, direct: Bool = false) {
        // Liegt das Dock im Weg? Dann hinaufhüpfen, darüber laufen und wieder hinunter.
        if !direct, env.onFloor, let d = dockPlatform(env) {
            let to = unclamped ? x : clamp(x, env.minX, env.maxX)
            let span = dockSpan(d, env)
            if min(cat.x, to) < span.upperBound && max(cat.x, to) > span.lowerBound {
                pendingWalk = (to, run, p)
                if span.contains(cat.x) {
                    // steht schon hinter dem Dock → gleich hinauf
                    afterLanding = { [weak self] e in self?.continueOnDock(e) }
                    startJump(to: P(clamp(cat.x, d.minX + 20 * env.scale, d.maxX - 20 * env.scale), d.y), id: d.id, env: env)
                    return
                }
                let side: CGFloat = to >= cat.x ? 1 : -1
                let foot = (side > 0 ? span.lowerBound : span.upperBound) - side * 26 * env.scale
                startWalk(to: foot, run: run, env: env, purpose: .dockUp, unclamped: true, direct: true)
                return
            }
        }
        targetX = unclamped ? x : clamp(x, env.minX, env.maxX)
        purpose = p
        happyWalk = p == .user
        leaveBox()
        if abs(targetX - cat.x) < 6 { arrive(env); return }
        cat.facing = targetX > cat.x ? 1 : -1
        activity = run ? .run : .walk
        elapsed = 0
        duration = 60
    }

    func arrive(_ env: Environment) {
        let p = purpose
        purpose = .none
        switch p {
        case .dockArrive:
            let t = dockArriveThen
            dockArriveThen = nil
            if let t = t { t(env) } else { startIdle() }
        case .dockUp:
            guard let d = dockPlatform(env), let w = pendingWalk else { pendingWalk = nil; startIdle(); return }
            let side: CGFloat = w.x >= cat.x ? 1 : -1
            let s = env.scale
            let land = side > 0 ? d.minX + 22 * s : d.maxX - 22 * s
            afterLanding = { [weak self] e in self?.continueOnDock(e) }
            startJump(to: P(land, d.y), id: d.id, env: env)
        case .dockDown:
            guard let w = pendingWalk else { startIdle(); return }
            guard let d = dockPlatform(env) else { pendingWalk = nil; startIdle(); return }
            let x = dockLanding(d, env, left: w.x < cat.x).x
            afterLanding = { [weak self] e in
                guard let self = self else { return }
                if let t = self.dockDownThen { self.dockDownThen = nil; self.pendingWalk = nil; t(e); return }
                guard let w = self.pendingWalk else { self.startIdle(); return }
                self.pendingWalk = nil
                self.startWalk(to: w.x, run: w.run, env: e, purpose: w.purpose, unclamped: true, direct: true)
            }
            startJump(to: P(clamp(x, env.floorMinX, env.floorMaxX), env.floorY), id: nil, env: env)
        case .eat:
            if let f = food(env), abs(f.x - cat.x) < 70 * env.scale {
                cat.facing = f.x >= cat.x ? 1 : -1
                start(.eat, duration: .random(in: 8...14))
            } else { startIdle(watch: true) }
        case .play:
            start(.play, duration: .random(in: 10...22))
        case .user:
            if CGFloat.random(in: 0...1) < 0.35 { startMeow() } else { startIdle(watch: true) }
        case .rub:
            if rubTargetOK(env) { start(.rub, duration: .random(in: 3...5)) } else { startIdle(watch: true) }
        case .hide:
            cat.facing = cat.x < (env.screenMinX + env.screenMaxX) / 2 ? 1 : -1
            start(.hide, duration: .random(in: 8...25))
            watchingMouse = true
        case .gift:
            start(.gift, duration: 2.6)
        case .hop:
            hop(env)
        case .climb:
            guard let t = climbTarget, let pl = env.platforms.first(where: { $0.id == t.id
                && cat.x > $0.minX - 120 * env.scale && cat.x < $0.maxX + 120 * env.scale }) else {
                afterLanding = nil
                startIdle(watch: false)
                return
            }
            let s = env.scale
            let x = clamp(cat.x + cat.facing * 24 * s, pl.minX + 26 * s, max(pl.minX + 26 * s, pl.maxX - 26 * s))
            startJump(to: P(x, pl.y), id: pl.id, env: env)
        case .wall:
            guard let t = climbTarget, env.platforms.contains(where: { $0.id == t.id && abs($0.winMinX - t.winMinX) < 3 && abs($0.winMaxX - t.winMaxX) < 3 }) else {
                afterLanding = nil
                startIdle(watch: true)
                return
            }
            cat.x = wallX - wallDir * 45 * env.scale
            cat.facing = wallDir
            climbPause = .random(in: 0.6...1.6)
            onEffect?(.earTwitch)
            start(.climbWall, duration: .infinity)
        case .travel:
            onTravel?(travelTarget)
        case .enter:
            let f = afterEnter
            afterEnter = nil
            if let f = f { f(env) } else { startIdle() }
        case .spot:
            if spotKind == .box {
                guard let b = item(.box, env), abs(b - cat.x) < 20 * env.scale else { startIdle(); return }
                cat.x = b
                hopT = 0
                inBox = true
            }
            doSpotAction(env)
        case .sniff:
            cat.facing = env.mouse.x >= cat.x ? 1 : -1
            start(.sniff, duration: .random(in: 2.5...4))
            sniffTimer = 0.3
        case .peekIn:
            guard let sp = peekSpot, peekSpotValid(sp, env) else { startIdle(); return }
            // erst ganz verschwinden …
            startWalk(to: sp.edgeX + sp.dir * 78 * env.scale, run: Bool.random(), env: env, purpose: .peekDuck, unclamped: true)
        case .peekDuck:
            if sleepAfterDuck { sleepAfterDuck = false; start(.sleep, duration: .random(in: 300...1200)); return }
            guard let sp = peekSpot else { startIdle(); return }
            cat.facing = -sp.dir
            peekHidden = true
            // … und dann kurz, lang oder sehr lang warten
            start(.peek, duration: pick([(CGFloat.random(in: 2...6), CGFloat(1.0)), (.random(in: 8...25), 1.2), (.random(in: 40...120), 0.5)]))
        case .peekHide:
            guard let sp = peekSpot else { startIdle(); return }
            cat.facing = -sp.dir
            peekHidden = false
            onEffect?(.earTwitch)
            start(.peek, duration: pick([(CGFloat.random(in: 1.2...3), CGFloat(1.0)), (.random(in: 4...9), 1.0), (.random(in: 12...20), 0.35)]))
            watchingMouse = true
        case .peekOut:
            peekSpot = nil
            startIdle()
        case .zoom:
            if zoomLegs > 0 {
                zoomLegs -= 1
                let far = cat.x < (env.minX + env.maxX) / 2 ? env.maxX - .random(in: 0...120) : env.minX + .random(in: 0...120)
                startWalk(to: far, run: true, env: env, purpose: .zoom)
            } else {
                startIdle(watch: false)
                onEffect?(.earTwitch)
            }
        case .none:
            startIdle()
        }
    }

    func startMeow() {
        start(.meow, duration: 1.6)
        onEffect?(.meow)
    }

    func goTo(_ x: CGFloat, purpose p: Purpose, env: Environment) {
        let dir: CGFloat = x >= cat.x ? 1 : -1
        startWalk(to: x - dir * 36 * env.scale, run: false, env: env, purpose: p)
    }

    func goEat(_ env: Environment) {
        guard let f = food(env) else { startIdle(); return }
        goTo(f.x, purpose: .eat, env: env)
    }

    func goPlay(_ env: Environment) {
        guard ball(env) != nil else { startIdle(); return }
        start(.play, duration: .random(in: 10...22))
    }

    func goSleep(_ env: Environment) {
        if !env.onFloor {
            // hoch oben ist es auch gemütlich
            if CGFloat.random(in: 0...1) < 0.65 { goSpot(.here, .sleep, env) }
            else { descend(env) { [weak self] e in self?.goSleep(e) } }
            return
        }
        let winter: CGFloat = env.season == .winter ? 1.3 : 1
        let spots: [(Spot, CGFloat)] = [
            (.here, 0.7),
            (.box, item(.box, env) != nil ? (1.6 + pers.cheekiness * 0.5 + pers.curiosity * 0.3) * winter : 0),
            (.dock, dockPlatform(env) != nil ? 0.25 + pers.curiosity * 0.2 : 0),
        ]
        goSpot(pick(spots), .sleep, env)
    }

    /// Zu einem Lieblingsplatz gehen und dort schlafen bzw. faulenzen.
    func goSpot(_ spot: Spot, _ action: SpotAction, _ env: Environment) {
        if !env.onFloor && spot != .here {
            descend(env) { [weak self] e in self?.goSpot(spot, action, e) }
            return
        }
        spotKind = spot
        spotAction = action
        switch spot {
        case .here:
            doSpotAction(env)
        case .box:
            guard let x = item(.box, env) else { doSpotAction(env); return }
            startWalk(to: x, run: false, env: env, purpose: .spot, unclamped: true)
        case .dock:
            // aufs Dock hüpfen und sich dort hinlegen
            guard let d = dockPlatform(env) else { doSpotAction(env); return }
            goClimb(d, env: env) { [weak self] e in self?.doSpotAction(e) }
        }
    }

    func doSpotAction(_ env: Environment) {
        switch spotAction {
        case .sleep:
            if inBox || CGFloat.random(in: 0...1) < 0.3 {
                start(.knead, duration: .random(in: 3...5))  // erst treteln …
            } else {
                goSleepAfterDoze = true                      // … oder erst dösen, dann einschlafen
                start(.doze, duration: .random(in: 3...6))
            }
        case .lounge:
            start(.lounge, duration: .random(in: 15...45))
            watchingMouse = Bool.random()
        }
        spotKind = .here
    }

    // MARK: - Entscheiden

    func randomWalkTarget(_ env: Environment, far: Bool = false) -> CGFloat {
        var dir: CGFloat = Bool.random() ? 1 : -1
        let reach = 0.6 + pers.curiosity * 0.8
        let dist = far ? CGFloat.random(in: 400...1200) : CGFloat.random(in: 100...550) * reach
        if cat.x + dir * dist > env.maxX || cat.x + dir * dist < env.minX { dir = -dir }
        return clamp(cat.x + dir * dist, env.minX, env.maxX)
    }

    func decideNext(_ env: Environment) {
        let e = cat.energy
        let s = slot(env.hour)
        let tired: CGFloat = e < 20 ? 8 : e < 40 ? 2.5 : e < 60 ? 0.8 : 0.15
        let hasFood = food(env) != nil
        let hasBall = ball(env) != nil
        let hungry = cat.satiety < 40
        let lazy = 1.3 - pers.activity * 0.6
        let floor = env.onFloor
        let roomy = env.maxX - env.minX > 160 * env.scale
        let summer: CGFloat = env.season == .summer ? 1.3 : 1
        let canClimb = !climbCandidates(env).isEmpty && e > 30
        let close = cat.affection / 100

        var w: [(Choice, CGFloat)] = [
            (.idle, 3),
            (.walk, !roomy ? 0.2 : 2.6 * (0.4 + e / 100) * (0.5 + pers.activity) * (0.7 + pers.curiosity * 0.6) * (floor ? 1 : 0.4)),
            (.run, (e < 60 || !floor) ? 0 : 0.5 * pers.activity),
            (.doze, (e < 70 ? 1.1 : 0.25) * lazy),
            (.sleep, tired * lazy + (env.userIdle > 300 ? 6 : 0)),
            (.eat, hasFood ? (hungry ? 12 : cat.satiety < 75 ? 1.2 : 0) : 0),
            (.meow, (hungry && !hasFood) ? 1.2 : (0.12 + close * 0.35) * (0.6 + pers.affection * 0.6 + pers.cheekiness * 0.4)),
            (.play, (hasBall && e > 30) ? 1.8 * (0.4 + pers.playfulness * 1.2) : 0),
            (.purr, (0.1 + close * 0.7) * (0.6 + pers.affection * 0.8)),
            (.user, !floor ? 0 : close * 0.8 * (0.4 + pers.affection * 1.2)),
            (.groom, 1.0),
            (.lounge, 0.7 * lazy * summer),
            (.special, (e < 35 || !floor) ? 0 : 0.35 * (0.5 + pers.playfulness * 0.5 + pers.curiosity * 0.5)),
            (.climb, canClimb ? 0.45 * (0.4 + pers.curiosity) * (0.5 + pers.courage) * (floor ? 1 : 0.5) : 0),
            (.descend, floor ? 0 : 1.3 + (hungry ? 6 : 0)),
            // Ab und zu von Fenster zu Fenster gumpen
            (.hop, floor || e < 35 || hopCandidates(env).isEmpty ? 0 : 0.9 * (0.4 + pers.curiosity) * (0.5 + pers.courage)),
            (.travel, env.canTravel && env.screens.count > 1 && floor && e > 40 ? 0.25 + pers.curiosity * 0.25 : 0),
        ]
        if floor && !hasFood && hungry { w[1].1 += 0.8 }   // „sucht“ selbst etwas
        for i in w.indices { w[i].1 *= dayFactor(w[i].0, s) }

        switch pick(w) {
        case .walk: startWalk(to: randomWalkTarget(env), run: false, env: env)
        case .run: startWalk(to: randomWalkTarget(env, far: true), run: true, env: env)
        case .doze:
            goSleepAfterDoze = false
            start(.doze, duration: .random(in: 4...9))
        case .sleep: goSleep(env)
        case .eat: goEat(env)
        case .meow: startMeow()
        case .play: goPlay(env)
        case .purr: start(.purr, duration: .random(in: 5...10))
        case .groom: start(.groom, duration: .random(in: 4...9))
        case .lounge:
            if floor, dockPlatform(env) != nil, CGFloat.random(in: 0...1) < 0.15 {
                goSpot(.dock, .lounge, env)
            } else {
                goSpot(.here, .lounge, env)
            }
        case .user:
            if abs(env.mouse.x - cat.x) > 80 * env.scale {
                startWalk(to: env.mouse.x, run: false, env: env, purpose: .user)
            } else {
                startMeow()
            }
        case .special: startSpecial(env)
        case .climb:
            // Am liebsten aufs Fenster, in dem du gerade arbeitest.
            let cands = climbCandidates(env)
            let front = cands.first { $0.isFront }
            if let pl = (front != nil && CGFloat.random(in: 0...1) < 0.6) ? front : cands.randomElement() {
                goClimb(pl, env: env)
            } else { startIdle() }
        case .hop:
            goHop(env)
        case .descend:
            descend(env)
        case .travel:
            let target = (0..<env.screens.count).filter { $0 != env.home }.randomElement() ?? env.home
            startTravel(to: target, env: env)
        case .idle:
            startIdle(watch: Bool.random() && hypot(env.mouse.x - cat.x, env.mouse.y - cat.y) < 700)
        }
    }

    func pick<T>(_ w: [(T, CGFloat)]) -> T {
        let total = w.reduce(0) { $0 + max(0, $1.1) }
        var r = CGFloat.random(in: 0..<max(total, 0.0001))
        for (c, weight) in w where weight > 0 {
            if r < weight { return c }
            r -= weight
        }
        return w[0].0
    }

    enum Special { case tailChase, zoomies, butterfly, hide, gift, sniff, peek, dock, visit }

    // MARK: - Externe Ereignisse

    func begin(env: Environment) {
        // Büsi spaziert vom Bildschirmrand herein.
        startWalk(to: CGFloat.random(in: lerp(env.minX, env.maxX, 0.45)...lerp(env.minX, env.maxX, 0.85)), run: false, env: env)
    }

    /// Alles abbrechen (z. B. beim Bildschirmwechsel per Menü).
    func reset() {
        hopTarget = nil
        pendingWalk = nil
        dockDownThen = nil
        dockArriveThen = nil
        afterLanding = nil
        afterTravel = nil
        afterEnter = nil
        climbTarget = nil
        peekSpot = nil
        inBox = false
        startIdle()
    }

    var isBusy: Bool { activity == .held || activity == .falling || activity == .jump || activity == .climbWall }
    var isAsleep: Bool { activity == .sleep || activity == .doze }
    /// Zu beschäftigt (oder zu hoch oben), um sich von etwas Neuem ablenken zu lassen
    func isOccupied(_ env: Environment) -> Bool {
        isBusy || isAsleep || activity == .eat || activity == .play || activity == .laser || !env.onFloor
    }

    func call(env: Environment) {
        if isBusy { return }
        if isAsleep {
            if CGFloat.random(in: 0...1) < 0.55 + pers.affection * 0.35 {
                walkToMouseAfterWake = true
                wake()
            } else {
                onEffect?(.earTwitch)   // hat's gehört, schläft aber weiter
            }
            return
        }
        let ignore = clamp(0.25 - cat.affection * 0.0015 + pers.cheekiness * 0.15 - pers.affection * 0.1, 0.03, 0.35)
        if CGFloat.random(in: 0...1) < ignore {
            onEffect?(.earTwitch)       // keine Lust
            startIdle(watch: true)
        } else {
            if CGFloat.random(in: 0...1) < 0.4 { onEffect?(.meow) }
            comeToMouse(env)
        }
    }

    /// Zum Mauszeiger – notfalls runterspringen oder den Bildschirm wechseln.
    func comeToMouse(_ env: Environment) {
        let run = pers.activity > 0.7
        let go: (Environment) -> Void = { [weak self] e in
            self?.startWalk(to: e.mouse.x, run: run, env: e)
            self?.happyWalk = true
        }
        let mouseUpHere = env.mouse.y > env.groundY - 20 && env.mouse.y < env.groundY + 250 * env.scale
            && env.mouse.x > env.minX - 60 && env.mouse.x < env.maxX + 60
        if env.canTravel, let ms = env.mouseScreen, ms != env.home {
            startTravel(to: ms, env: env, then: go)
        } else if !env.onFloor && !mouseUpHere {
            descend(env, then: go)
        } else {
            go(env)
        }
    }

    func pet(env: Environment) {
        switch activity {
        case .held, .falling, .wake, .startle: return
        case .sleep:
            onEffect?(.heart)
            elapsed = max(0, elapsed - 20)   // schläft zufrieden weiter
        case .petted:
            duration = max(duration, elapsed + 2.5)
            cat.gotPetted()
            onEffect?(.heart)
        case .eat:
            onEffect?(.heart)               // frisst weiter, freut sich aber
            cat.gotPetted()
        default:
            let refuse = clamp(0.16 - cat.affection * 0.0015 + (1 - pers.affection) * 0.12 - 0.06, 0.02, 0.3)
            if CGFloat.random(in: 0...1) < refuse {
                // Gerade keine Lust auf Streicheleinheiten.
                onEffect?(.earTwitch)
                let away: CGFloat = env.mouse.x > cat.x ? -1 : 1
                startWalk(to: cat.x + away * .random(in: 150...350), run: false, env: env)
            } else {
                start(.petted, duration: 2.8)
                cat.gotPetted()
                onEffect?(.heart)
            }
        }
    }

    /// Futter wurde hingestellt.
    func foodPlaced(env: Environment) {
        if isBusy || activity == .eat { return }
        if cat.satiety < 85 {
            if isAsleep {
                if cat.satiety < 50 { walkToMouseAfterWake = false; wake() }   // Futterduft weckt
                return
            }
            onEffect?(.earTwitch)
            descend(env) { [weak self] e in self?.goEat(e) }
        } else {
            onEffect?(.earTwitch)        // bemerkt es, hat aber keinen Hunger
        }
    }

    /// Ball rollt – spannend oder unheimlich?
    func ballMoved(env: Environment) {
        if isOccupied(env) { return }
        let chance = cat.energy > 25 ? clamp(0.45 + pers.playfulness * 0.5, 0.2, 0.95) : 0.1
        if CGFloat.random(in: 0...1) < chance { goPlay(env) } else { watchingMouse = false }
    }

    func playRequested(env: Environment) {
        if isBusy { return }
        if isAsleep || cat.energy < 20 { onEffect?(.earTwitch); return }
        descend(env) { [weak self] e in self?.goPlay(e) }
    }

    /// „Spielen“ mit dem Schmetterling: er flattert herbei, sie springt danach.
    func butterflyRequested(env: Environment) {
        if isBusy { return }
        if isAsleep || cat.energy < 20 { onEffect?(.earTwitch); return }
        descend(env) { [weak self] _ in
            self?.start(.butterfly, duration: 8)
            self?.countPlay("Schmetterling")
        }
    }

    /// Ein Karton ist aufgetaucht – Katzen können nicht widerstehen.
    func boxAppeared(env: Environment) {
        if isOccupied(env) { return }
        onEffect?(.earTwitch)
        if CGFloat.random(in: 0...1) < 0.45 + pers.curiosity * 0.4 {
            goSpot(.box, Bool.random() ? .lounge : .sleep, env)
        } else {
            startIdle(watch: false)
        }
    }

    func sendToSleep(env: Environment) {
        guard !isBusy, activity != .sleep else { return }
        goSleep(env)
    }

    func wake() {
        guard isAsleep else { return }
        start(.wake, duration: 5.8)
    }

    /// Mac entsperrt / aufgewacht / Nutzer zurück.
    func greet(env: Environment) {
        if isAsleep {
            if CGFloat.random(in: 0...1) < 0.35 + pers.affection * 0.4 { wake() } else { onEffect?(.earTwitch) }
        } else if activity == .idle || activity == .lounge || activity == .groom {
            watchingMouse = true
            onEffect?(.earTwitch)
            if CGFloat.random(in: 0...1) < 0.3 + cat.affection / 200 { startMeow() }
        }
    }

    func beginHold() {
        cat.surfaceID = nil
        afterLanding = nil
        start(.held, duration: .infinity)
    }

    func endHold() {
        cat.vy = 0
        start(.falling, duration: .infinity)
    }

    // MARK: - Update

    /// Bewegt Büsi Richtung x; true = angekommen.
    func moveToward(_ x: CGFloat, maxSpeed: CGFloat, dt: CGFloat) -> Bool {
        let dx = x - cat.x
        wantSpeed = min(maxSpeed, abs(dx) * 2.5 + 12)
        let step = speed * dt
        if abs(dx) <= max(step, 1) {
            cat.x = x
            wantSpeed = 0
            return true
        }
        cat.facing = dx > 0 ? 1 : -1
        cat.x += cat.facing * step
        return false
    }

    var greetDay: String {
        get { UserDefaults.standard.string(forKey: "lastGreetDay") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "lastGreetDay") }
    }

    static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    func checkMorningGreeting(_ env: Environment) {
        guard env.hour >= 6, env.hour < 12, env.userIdle < 10 else { return }
        let today = Self.dayFormatter.string(from: Date())
        guard greetDay != today else { return }
        switch activity {
        case .idle, .walk, .lounge, .groom, .purr:
            greetDay = today
            onEffect?(.meow)
            startWalk(to: env.mouse.x, run: false, env: env, purpose: .user)
        case .sleep, .doze:
            greetDay = today
            walkToMouseAfterWake = true
            wake()
        default: break
        }
    }

    func update(dt: CGFloat, env: Environment) {
        elapsed += dt
        let surfaceBefore = cat.surfaceID
        var p = Pose()
        transitionSpeed = 5
        wantSpeed = 0
        var wantHop: CGFloat = 0
        cat.tick(dt: dt)
        startleCooldown -= dt

        // Nutzer kommt nach langer Pause zurück?
        if lastUserIdle > 300 && env.userIdle < 2 { greet(env: env) }
        lastUserIdle = env.userIdle
        checkBehindDock(env)
        checkOffscreen(env)
        checkMorningGreeting(env)
        checkStartle(env)
        checkRub(env, dt: dt)
        checkLaser(env)
        checkBirthday(env)
        if inBox, item(.box, env).map({ abs($0 - cat.x) > 16 * env.scale }) ?? true { inBox = false }
        if hopT >= 0 {
            hopT += dt
            wantHop = 22 * sin(.pi * min(1, hopT / 0.4))
            if hopT > 0.4 { hopT = -1 }
        }

        switch activity {
        case .idle:
            p.tailEnergy = 0.35
            updateLookAndTilt(dt: dt, env: env)
            p.headTilt = tilt
            cat.energy -= 0.012 * dt
            if elapsed > duration { decideNext(env) }

        case .walk, .run:
            let run = activity == .run
            p.stand = 1
            p.tailEnergy = run ? 0.9 : 0.5
            p.tailHook = happyWalk && !run ? 1 : 0
            lookTarget = P(0.4, 0)
            cat.energy -= (run ? 0.12 : 0.03) * dt
            let maxSpeed: CGFloat = purpose == .zoom ? 290 : run ? 230 : 40 + 18 * pers.activity
            if moveToward(targetX, maxSpeed: maxSpeed, dt: dt) { arrive(env) }

        case .doze:
            p.eyeOpen = 0.28 + 0.12 * sin(elapsed * 1.7)
            p.headDrop = 1
            p.tailEnergy = 0.12
            transitionSpeed = 1.5
            watchingMouse = false
            lookTarget = P(0, -0.4)
            cat.energy += 0.01 * dt
            if elapsed > duration {
                if goSleepAfterDoze {
                    let night = slot(env.hour) == .night
                    let lazy = 0.7 + (1 - pers.activity) * 0.6
                    start(.sleep, duration: CGFloat.random(in: night ? 900...2400 : 180...1200) * lazy)
                } else {
                    startIdle()
                    onEffect?(.earTwitch)
                }
            }

        case .sleep:
            p.curl = 1
            p.belly = bellyUp ? 1 : 0
            p.eyeOpen = 0
            p.tailEnergy = 0.08
            transitionSpeed = 1.2
            cat.energy += 0.08 * dt
            zTimer -= dt
            if zTimer <= 0 && elapsed > 2.5 {
                zTimer = .random(in: 1.4...2.4)
                onEffect?(.z)
            }
            let rested = cat.energy >= 98 && elapsed > 90
            if (elapsed > duration && cat.energy > 40) || rested { wake() }

        case .wake:
            // Aufwachen → gähnen → strecken → sitzen
            transitionSpeed = 2.5
            if elapsed < 1.6 {
                p.eyeOpen = 0.35
                p.headDrop = 0.6
            } else if elapsed < 3.3 {
                if !flag { flag = true; onEffect?(.yawn) }
                p.eyeOpen = 0.05
                p.yawn = 1
                p.headTilt = -0.08
                p.tailEnergy = 0.3
            } else if elapsed < 5.0 {
                p.stand = 1
                p.stretch = 1
                p.eyeOpen = 0.55
                p.tailEnergy = 0.6
            }
            if elapsed > duration {
                if walkToMouseAfterWake {
                    walkToMouseAfterWake = false
                    comeToMouse(env)
                } else if cat.satiety < 50 && food(env) != nil {
                    goEat(env)
                } else {
                    startIdle(watch: true)
                }
            }

        case .petted:
            p.happy = 1
            p.eyeOpen = 0
            p.headTilt = 0.16
            p.tailEnergy = 0.85
            heartTimer -= dt
            if heartTimer <= 0 {
                heartTimer = 0.45
                onEffect?(.heart)
            }
            if elapsed > 1 { cat.remember(.firstPurr) }
            purrTimer -= dt
            if purrTimer <= 0 {
                purrTimer = 1.6
                onEffect?(.purr)
            }
            if elapsed > duration { startIdle(watch: true) }

        case .eat:
            p.stand = 1
            p.eat = 1
            p.eyeOpen = 0                  // geniesst mit geschlossenen Augen
            p.happy = 1
            p.tailEnergy = 0.3
            transitionSpeed = 4
            if elapsed > 0.6 { cat.satiety += (world?.eat(8 * dt) ?? 0) * 1.1 }
            let done = cat.satiety >= 98 || food(env) == nil
            if elapsed > duration || (done && elapsed > 1) {
                if CGFloat.random(in: 0...1) < 0.5 {
                    start(.groom, duration: .random(in: 3...6))   // nach dem Essen putzen
                } else {
                    startIdle(watch: true)
                }
            }

        case .play:
            updatePlay(&p, dt: dt, env: env)

        case .meow:
            p.eyeOpen = 1
            p.headTilt = 0.12
            p.yawn = (elapsed > 0.1 && elapsed < 0.75) ? 0.4 : 0
            p.tailEnergy = 0.6
            watchingMouse = true
            updateLookAndTilt(dt: dt, env: env)
            if elapsed > duration {
                if cat.satiety < 45 && food(env) != nil { goEat(env) } else { startIdle(watch: true) }
            }

        case .purr:
            p.happy = 1
            p.eyeOpen = 0
            p.headTilt = 0.08
            p.tailEnergy = 0.25
            purrTimer -= dt
            if purrTimer <= 0 {
                purrTimer = 1.8
                onEffect?(.purr)
            }
            if elapsed > duration { startIdle() }

        case .groom:
            p.groom = 1
            p.eyeOpen = 0
            p.tailEnergy = 0.2
            p.headTilt = sin(elapsed * 0.8) * 0.06
            transitionSpeed = 4
            if elapsed > duration { startIdle() }

        case .lounge:
            if loafing { p.loaf = 1 } else { p.curl = 0.82 }
            p.eyeOpen = (loafing ? 0.7 : 0.55) + 0.1 * sin(elapsed * 0.5)
            p.tailEnergy = 0.3
            transitionSpeed = 1.5
            cat.energy += 0.02 * dt
            updateLookAndTilt(dt: dt, env: env)
            if elapsed > duration { startIdle() }

        case .tailChase:
            p.stand = 1
            p.tailEnergy = 1
            p.headTilt = -0.1
            flipTimer -= dt
            if flipTimer <= 0 {
                flipTimer = .random(in: 0.28...0.4)
                cat.facing = -cat.facing
            }
            wantSpeed = 110
            cat.x = clamp(cat.x + cat.facing * speed * dt * 0.35, env.minX, env.maxX)
            lookTarget = P(-0.8, -0.3)
            cat.energy -= 0.1 * dt
            if elapsed > duration {
                startIdle(watch: false)
                onEffect?(.earTwitch)
            }

        case .butterfly:
            updateButterfly(&p, hop: &wantHop, dt: dt)

        case .startle:
            p.arch = elapsed < 1.1 ? 1 : 0
            p.stand = 1
            p.eyeOpen = 1
            p.tailEnergy = 0.2
            transitionSpeed = 12
            if elapsed < 0.45 { wantHop = 18 * sin(.pi * elapsed / 0.45) }
            if elapsed > duration {
                let away: CGFloat = (ball(env)?.x ?? env.mouse.x) > cat.x ? -1 : 1
                startWalk(to: cat.x + away * .random(in: 200...450), run: true, env: env)
            }

        case .hide:
            p.tailEnergy = 0.25
            p.headTilt = 0.1
            updateLookAndTilt(dt: dt, env: env)
            if elapsed > duration {
                startWalk(to: randomWalkTarget(env), run: false, env: env)
            }

        case .gift:
            p.eyeOpen = 1
            p.headTilt = 0.14
            p.tailEnergy = 0.8
            if !flag && elapsed > 0.6 {
                flag = true
                world?.placeGift(x: cat.x + cat.facing * 38 * env.scale, y: env.groundY, variant: giftVariant(env))
                cat.stats.gifts += 1
                cat.remember(.firstGift)
                onEffect?(.gift)
                onEffect?(.meow)
            }
            if elapsed > duration { startIdle(watch: true) }

        case .jump:
            updateJump(&p, dt: dt, env: env)

        case .peek:
            p.tailEnergy = 0.3
            p.headTilt = 0.12
            p.eyeOpen = 1
            updateLookAndTilt(dt: dt, env: env)
            updatePeek(&p, dt: dt, env: env)

        case .sniff:
            p.stand = 0.7
            p.eyeOpen = 0.8
            p.headTilt = 0.1 + sin(elapsed * 2.2) * 0.06
            p.tailEnergy = 0.6
            watchingMouse = true
            updateLookAndTilt(dt: dt, env: env)
            sniffTimer -= dt
            if sniffTimer <= 0 {
                sniffTimer = .random(in: 0.7...1.1)
                onEffect?(.sniff)
            }
            if elapsed > duration { startIdle(watch: true) }

        case .laser:
            updateLaser(&p, hop: &wantHop, dt: dt, env: env)

        case .climbWall:
            updateClimbWall(&p, dt: dt, env: env)

        case .knead:
            p.stand = 0.35
            p.knead = 1
            p.eyeOpen = 0
            p.happy = 1
            p.tailEnergy = 0.3
            transitionSpeed = 3
            purrTimer -= dt
            if purrTimer <= 0 { purrTimer = 1.8; onEffect?(.purr) }
            if elapsed > duration {
                goSleepAfterDoze = true
                start(.doze, duration: .random(in: 2...4))
            }

        case .rub:
            updateRub(&p, dt: dt, env: env)

        case .held:
            p.held = 1
            p.eyeOpen = 1
            p.tailEnergy = 0.5
            transitionSpeed = 10
            lookTarget = P(0, -0.6)

        case .falling:
            p.held = 0.6
            p.eyeOpen = 1
            transitionSpeed = 10
            let prevY = cat.y
            cat.vy -= 2400 * dt
            cat.y += cat.vy * dt
            let s = env.scale
            if let pl = env.platforms.first(where: { cat.x > $0.minX + 10 * s && cat.x < $0.maxX - 10 * s
                                                     && prevY >= $0.y - 1 && cat.y <= $0.y }) {
                cat.y = pl.y
                cat.vy = 0
                cat.surfaceID = pl.id
                onEffect?(.earTwitch)
                startIdle(watch: true)
            } else if cat.y <= env.floorY {
                cat.y = env.floorY
                cat.vy = 0
                cat.surfaceID = nil
                cat.x = clamp(cat.x, env.floorMinX, env.floorMaxX)
                onEffect?(.earTwitch)
                startIdle(watch: true)
            }
        }

        // (nicht im Bild, in dem sie gerade gelandet ist – env kennt die neue Fläche noch nicht)
        if activity != .falling && activity != .held && activity != .jump && activity != .climbWall && cat.surfaceID == surfaceBefore {
            cat.y = env.groundY
        }

        // Im Karton liegt sie etwas erhöht
        let lift: CGFloat = !isBusy && env.onFloor && inBox ? 3 : 0
        groundLift = approach(groundLift, lift, speed: 8, dt: dt)
        hop = wantHop
        airborne = approach(airborne, activity == .jump && elapsed > 0.28 && !flag ? 1 : 0, speed: 14, dt: dt)

        speed = approach(speed, wantSpeed, speed: 6, dt: dt)
        target = p
    }

    // MARK: - Jahrestag & Entwickler-Hilfe

    var birthdayGiftYear: Int {
        get { UserDefaults.standard.integer(forKey: "birthdayGiftYear") }
        set { UserDefaults.standard.set(newValue, forKey: "birthdayGiftYear") }
    }

    /// Am Jahrestag der Adoption bringt Büsi ein kleines Geschenk.
    func checkBirthday(_ env: Environment) {
        guard env.birthday, env.onFloor, env.userIdle < 30 else { return }
        let year = Calendar.current.component(.year, from: Date())
        guard birthdayGiftYear != year, !(world?.hasGift ?? true) else { return }
        switch activity {
        case .idle, .lounge, .groom, .purr:
            birthdayGiftYear = year
            startSpecial(.gift, env: env)
        default: break
        }
    }

    /// Unterbrochen, während sie ausserhalb des Bildschirms war (z. B. beim Hereinspazieren)?
    /// Dann kommt sie zuerst herein – sonst wäre sie unsichtbar.
    func checkOffscreen(_ env: Environment) {
        guard env.onFloor, !isBusy, activity != .walk, activity != .run, activity != .hide else { return }
        let m = 16 * env.scale                      // ab 20 wird sie ausgeblendet
        guard cat.x < env.screenMinX - m || cat.x > env.screenMaxX + m else { return }
        startWalk(to: clamp(cat.x, env.minX + 60 * env.scale, env.maxX - 60 * env.scale), run: false, env: env)
    }

    /// Entwickler-Hilfe: Ereignis gezielt auslösen (BUESI_DEBUG_SEQ).
    func debugTrigger(_ cmd: String, env: Environment) {
        switch cmd {
        case "climb":
            if let pl = climbCandidates(env).first { goClimb(pl, env: env) } else { print("debug: keine Plattform erreichbar") }
        case "visit": startSpecial(.visit, env: env)
        case "hop": goHop(env)
        case "window":
            if let pl = climbCandidates(env).filter({ $0.id >= 0 }).randomElement() { goClimb(pl, env: env) }
        case "descend": descend(env)
        case "travel": startTravel(to: env.home == 0 ? 1 : 0, env: env)
        case "peek": startSpecial(.peek, env: env)
        case "sniff": startSpecial(.sniff, env: env)
        case "gift": startSpecial(.gift, env: env)
        case "box": goSpot(.box, .sleep, env)
        case "dock": goSpot(.dock, .sleep, env)
        case "wake": wake()
        case "knead": start(.knead, duration: 4)
        case "loaf": start(.lounge, duration: 20); loafing = true
        case "belly": start(.sleep, duration: 40); bellyUp = true
        case "idle": startIdle()
        default: print("debug: unbekannt \(cmd)")
        }
    }

    // MARK: - Blick

    func updateLookAndTilt(dt: CGFloat, env: Environment) {
        nextLookChange -= dt
        nextTiltChange -= dt
        if watchingMouse {
            let dx = env.mouse.x - cat.x
            let dy = env.mouse.y - (cat.y + 60 * env.scale)
            let len = max(1, hypot(dx, dy))
            let strength = clamp(len / 120, 0, 1)
            lookTarget = P(dx / len * strength * cat.facing, dy / len * strength)
            // Zum Mauszeiger umdrehen, wenn er hinter ihr ist
            if activity != .hide && dx * cat.facing < -60 && CGFloat.random(in: 0...1) < dt * 0.8 { cat.facing = -cat.facing }
        } else if nextLookChange <= 0 {
            nextLookChange = .random(in: 1.5...4)
            lookTarget = Bool.random() ? .zero : P(.random(in: -1...1), .random(in: -0.6...0.6))
        }
        if nextTiltChange <= 0 {
            nextTiltChange = .random(in: 2...6)
            tilt = CGFloat.random(in: 0...1) < 0.25 + pers.curiosity * 0.2 ? .random(in: -0.18...0.18) : 0
        }
    }
}
