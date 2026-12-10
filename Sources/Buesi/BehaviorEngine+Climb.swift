import CoreGraphics
import Foundation

/// Springen, Klettern und Herunterkommen
extension BehaviorEngine {

    func startJump(to p: CGPoint, id: Int?, env: Environment) {
        leaveBox()
        jumpFrom = P(cat.x, cat.y)
        jumpTo = p
        jumpTargetID = id
        if abs(p.x - cat.x) > 2 { cat.facing = p.x > cat.x ? 1 : -1 }
        let dy = p.y - cat.y
        jumpDur = clamp(0.36 + sqrt(abs(dy)) / 52, 0.42, 1.1)
        jumpApex = max(cat.y, p.y) - cat.y + (dy > 0 ? 26 : 16) * env.scale
        start(.jump, duration: 0.28 + jumpDur + 0.24)
    }

    /// Höhe während des Sprungs: Parabel durch Start und Ziel mit Scheitel knapp über dem höheren Punkt.
    func jumpY(_ k: CGFloat) -> CGFloat {
        let y0 = jumpFrom.y, dy = jumpTo.y - jumpFrom.y
        let a = jumpApex
        let b = 2 * a + 2 * sqrt(max(0, a * a - a * dy))
        let c = dy - b
        return y0 + b * k + c * k * k
    }

    func updateJump(_ p: inout Pose, dt: CGFloat, env: Environment) {
        let crouch: CGFloat = 0.28
        let up = jumpTo.y > jumpFrom.y + 4
        transitionSpeed = 12
        p.eyeOpen = 1
        p.tailEnergy = 0.9
        if elapsed < crouch {
            p.stand = 0.25
            lookTarget = P(0.5, up ? 0.9 : -0.7)
            cat.y = jumpFrom.y
        } else if elapsed < crouch + jumpDur {
            let k = (elapsed - crouch) / jumpDur
            cat.x = lerp(jumpFrom.x, jumpTo.x, k)
            cat.y = jumpY(k)
            p.stand = 1
            p.stretch = up ? 0.55 * (1 - k) + 0.1 : 0.2 + 0.3 * k
            lookTarget = P(0.5, up ? 0.6 : -0.8)
        } else {
            if !flag {
                flag = true
                cat.x = jumpTo.x
                cat.y = jumpTo.y
                cat.surfaceID = jumpTargetID
            }
            cat.y = jumpTo.y
            p.stand = 0.45
            if elapsed > duration {
                let f = afterLanding
                afterLanding = nil
                if let f = f { f(env) } else { startIdle() }
            }
        }
    }

    /// Vom Fenster auf den Boden springen.
    func descend(_ env: Environment, then: ((Environment) -> Void)? = nil) {
        guard !env.onFloor else {
            if let t = then { t(env) } else { startIdle() }
            return
        }
        afterLanding = then
        let s = env.scale
        var x = cat.x + cat.facing * 70 * s
        if x < env.floorMinX || x > env.floorMaxX { x = cat.x - cat.facing * 70 * s }
        x = clamp(x, env.floorMinX, env.floorMaxX)
        if let d = dockPlatform(env), cat.surfaceID != d.id, dockSpan(d, env).contains(x) {
            // von einem Fenster herunter, das Dock liegt darunter → aufs Dock
            startJump(to: P(clamp(x, d.minX + 20 * s, d.maxX - 20 * s), d.y), id: d.id, env: env)
            return
        }
        if let d = dockPlatform(env), cat.surfaceID == d.id {
            // vom Dock seitlich hinunter, nie dahinter
            let land = dockLanding(d, env, left: cat.x - d.minX < d.maxX - cat.x)
            let left = land.left
            x = land.x
            let edge = left ? d.minX + 20 * s : d.maxX - 20 * s
            if abs(cat.x - edge) > 10 * s {
                pendingWalk = (x, false, .none)
                dockDownThen = afterLanding ?? { [weak self] _ in self?.startIdle() }
                afterLanding = nil
                startWalk(to: edge, run: false, env: env, purpose: .dockDown, unclamped: true, direct: true)
                return
            }
        }
        startJump(to: P(x, env.floorY), id: nil, env: env)
    }

    func goClimb(_ pl: Platform, env: Environment, then: ((Environment) -> Void)? = nil) {
        climbTarget = pl
        afterLanding = then
        let s = env.scale
        if pl.id == DesktopWorld.dockID, env.onFloor {
            // aufs Dock: seitlich hinaufhüpfen, dann zu einem Plätzchen darauf
            afterLanding = nil
            let x = CGFloat.random(in: (pl.minX + 30 * s)...max(pl.minX + 31 * s, pl.maxX - 30 * s))
            pendingWalk = (x, false, .dockArrive)
            dockArriveThen = then
            let span = dockSpan(pl, env)
            let left = abs(cat.x - span.lowerBound) < abs(cat.x - span.upperBound)   // hinauf von ihrer Seite
            let foot = left ? span.lowerBound - 26 * s : span.upperBound + 26 * s
            startWalk(to: foot, run: false, env: env, purpose: .dockUp, unclamped: true, direct: true)
            return
        }
        if pl.y - env.groundY >= Self.maxJump * s, let e = climbEdge(pl, env) {
            // zu hoch zum Springen → zur Seitenkante laufen und hochklettern
            wallX = e.x
            wallDir = e.dir
            startWalk(to: e.x - e.dir * 45 * s, run: false, env: env, purpose: .wall, unclamped: true)
            return
        }
        let lo = max(pl.minX + 30 * s, env.minX), hi = min(pl.maxX - 30 * s, env.maxX)
        let x = lo < hi ? CGFloat.random(in: lo...hi) : clamp((pl.minX + pl.maxX) / 2, env.minX, env.maxX)
        let side: CGFloat = x >= cat.x ? 1 : -1
        startWalk(to: x - side * 10 * s, run: false, env: env, purpose: .climb)
    }

    /// Das Fenster ist weg – runterfallen.
    func surfaceLost() {
        guard activity != .jump, activity != .held else { return }
        cat.surfaceID = nil
        cat.vy = 60
        start(.falling, duration: .infinity)
    }

    func updateClimbWall(_ p: inout Pose, dt: CGFloat, env: Environment) {
        let s = env.scale
        p.stand = 1
        p.climb = 1
        p.eyeOpen = 1
        p.tailEnergy = 0.8
        lookTarget = P(0.6, 0)
        transitionSpeed = 8
        // Fenster weg oder verschoben → runterpurzeln
        guard let t = climbTarget, let pl = env.platforms.first(where: { $0.id == t.id }),
              abs(pl.winMinX - t.winMinX) < 3, abs(pl.winMaxX - t.winMaxX) < 3 else {
            afterLanding = nil
            cat.vy = 0
            onEffect?(.startle)
            start(.falling, duration: .infinity)
            return
        }
        if elapsed < climbPause {
            cat.y = env.floorY                       // kurz hochschauen und Anlauf nehmen
            p.climb = clamp(elapsed / climbPause * 1.4, 0, 1)
            return
        }
        // Unter dem Fenster (Lücke zum Boden) ein Satz, dann Pfote um Pfote mit kleinen Pausen
        let gap = cat.y < pl.bottom + 10 * s
        let v = gap ? 320 * s : 160 * s * (0.55 + 0.45 * max(0, sin(elapsed * 5)))
        cat.y += v * dt
        wantSpeed = gap ? 120 : v / s
        if cat.y >= pl.y - 62 * s {
            let x = clamp(wallX + wallDir * 34 * s, pl.minX + 26 * s, max(pl.minX + 26 * s, pl.maxX - 26 * s))
            startJump(to: P(x, pl.y), id: pl.id, env: env)
        }
    }

    // MARK: Von Fenster zu Fenster

    /// Nachbarfenster, die sie von hier aus mit einem Satz erreicht: seitlich daneben, nicht zu weit, nicht zu hoch.
    /// Liefert die Absprungkante auf dem jetzigen Fenster und den Landepunkt drüben.
    func hopCandidates(_ env: Environment) -> [(pl: Platform, edgeX: CGFloat, landX: CGFloat)] {
        let s = env.scale
        guard let sid = cat.surfaceID, sid >= 0, let cur = env.platforms.first(where: { $0.id == sid }) else { return [] }
        var out: [(Platform, CGFloat, CGFloat)] = []
        for pl in env.platforms where pl.id != sid && pl.id >= 0 && pl.maxX - pl.minX > 70 * s {
            let dy = pl.y - cur.y
            guard dy > -320 * s, dy < 180 * s else { continue }
            if pl.minX > cur.maxX - 40 * s, pl.minX - cur.maxX < 230 * s {          // rechts daneben
                let edge = cur.maxX - 22 * s, land = min(pl.minX + 34 * s, pl.maxX - 26 * s)
                if land - edge > 30 * s, edge > cur.minX + 10 * s { out.append((pl, edge, land)) }
            } else if pl.maxX < cur.minX + 40 * s, cur.minX - pl.maxX < 230 * s {   // links daneben
                let edge = cur.minX + 22 * s, land = max(pl.maxX - 34 * s, pl.minX + 26 * s)
                if edge - land > 30 * s, edge < cur.maxX - 10 * s { out.append((pl, edge, land)) }
            }
        }
        return out.filter { $0.1 > env.screenMinX + 10 * s && $0.1 < env.screenMaxX - 10 * s
            && $0.2 > env.screenMinX + 10 * s && $0.2 < env.screenMaxX - 10 * s }
            .map { (pl: $0.0, edgeX: $0.1, landX: $0.2) }
    }

    /// Zur Kante laufen, kurz abschätzen – und hinüber.
    func goHop(_ env: Environment) {
        guard let c = hopCandidates(env).randomElement() else { startIdle(); return }
        hopTarget = (c.pl, c.landX)
        if abs(cat.x - c.edgeX) < 6 * env.scale { hop(env); return }
        startWalk(to: c.edgeX, run: false, env: env, purpose: .hop)
    }

    func hop(_ env: Environment) {
        let t = hopTarget
        hopTarget = nil
        // Fenster inzwischen weg oder verschoben → lieber bleiben
        guard let t = t, let pl = env.platforms.first(where: { $0.id == t.pl.id }),
              abs(pl.minX - t.pl.minX) < 20 * env.scale, abs(pl.y - t.pl.y) < 20 * env.scale else {
            startIdle(watch: false)
            return
        }
        let land = clamp(t.landX, pl.minX + 26 * env.scale, max(pl.minX + 26 * env.scale, pl.maxX - 26 * env.scale))
        startJump(to: P(land, pl.y), id: pl.id, env: env)
    }
}
