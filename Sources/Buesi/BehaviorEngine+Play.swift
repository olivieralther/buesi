import CoreGraphics
import Foundation

/// Spielen: Spielzeug, Laserpunkt/Federangel, Schmetterling, Erschrecken
extension BehaviorEngine {

    func updatePlay(_ p: inout Pose, dt: CGFloat, env: Environment) {
        p.tailEnergy = 0.95
        p.stand = 1
        guard let b = ball(env) else { startIdle(); return }

        let dx = b.x - cat.x
        let dir: CGFloat = dx >= 0 ? 1 : -1
        let reach = 30 * env.scale
        lookTarget = P(0.6, clamp((b.y - env.groundY) / 80, -0.5, 0.8))
        cat.energy -= 0.06 * dt

        if batTimer > 0 {
            // Pfote!
            batTimer -= dt
            p.stand = 0.35
            p.paw = 1
            if !kicked && batTimer < 0.22 {
                kicked = true
                world?.kickBall(vx: cat.facing * .random(in: 170...430) * (0.7 + pers.playfulness * 0.5), vy: .random(in: 40...240))
                cat.energy -= 0.8
            }
        } else if abs(dx) > reach * 1.4 || abs(b.vx) > 70 || b.y > env.groundY + 8 {
            // hinterher!
            let goal = b.x - dir * reach
            if moveToward(goal, maxSpeed: 150 + 80 * pers.activity, dt: dt) { cat.facing = dir }
            crouchTimer = 0
        } else {
            // anpirschen, dann zuschlagen
            cat.facing = dir
            p.stand = 0.3
            crouchTimer += dt
            if crouchTimer > 0.55 {
                batTimer = 0.42
                kicked = false
                crouchTimer = 0
            }
        }

        if elapsed > duration || cat.energy < 18 {
            countPlay(world?.toyName ?? "Wollknäuel")
            startIdle(watch: true)
        }
    }

    func checkLaser(_ env: Environment) {
        guard env.laser != nil else { return }
        switch activity {
        case .laser, .held, .falling, .jump, .sleep, .eat, .petted, .startle, .wake, .climbWall: return
        default: break
        }
        // nicht mitten im Bildschirmwechsel oder auf dem Weg aufs/vom Dock (sonst Hin und Her)
        let underway: [Purpose] = [.travel, .enter, .dockUp, .dockDown, .dockArrive, .climb, .wall]
        if underway.contains(purpose) || cat.energy < 15 { return }
        if cat.x < env.screenMinX - 16 * env.scale || cat.x > env.screenMaxX + 16 * env.scale { return }
        laserPounces = 0
        start(.laser, duration: .infinity)
    }

    func updateLaser(_ p: inout Pose, hop: inout CGFloat, dt: CGFloat, env: Environment) {
        guard let l = env.laser else {
            // Punkt ist weg – „Hä?“
            if laserPounces > 0 { countPlay(env.laserName) }
            startIdle(watch: false)
            onEffect?(.earTwitch)
            return
        }
        let s = env.scale
        p.tailEnergy = 1
        p.eyeOpen = 1
        let dx = l.x - cat.x
        let dir: CGFloat = dx >= 0 ? 1 : -1
        let high = l.y - env.groundY
        lookTarget = P(0.6, clamp(high / (120 * s), -0.6, 1))
        cat.energy -= 0.05 * dt
        if cat.energy < 15 {
            if laserPounces > 0 { countPlay(env.laserName) }
            start(.lounge, duration: .random(in: 20...40))
            watchingMouse = true
            return
        }
        if high < -40 * s && !env.onFloor && elapsed > 0.8 {
            descend(env) { [weak self] e in
                guard let self = self, e.laser != nil else { self?.startIdle(); return }
                self.start(.laser, duration: .infinity)
            }
            return
        }
        if high > 170 * s || high < -40 * s || l.x < env.minX - 30 * s || l.x > env.maxX + 30 * s {
            // zu hoch oder ausser Reichweite: gebannt zuschauen
            cat.facing = dir
            p.stand = 0.2
            p.headTilt = 0.15
            crouchTimer = 0
        } else if batTimer > 0 {
            batTimer -= dt
            let k = 1 - batTimer / 0.45
            hop = 26 * sin(.pi * clamp(k, 0, 1))
            p.stand = 1
            p.paw = 1
            cat.x += cat.facing * 60 * s * dt
        } else if abs(dx) > 26 * s {
            var goal = clamp(l.x - dir * 14 * s, env.minX, env.maxX)
            if env.onFloor, let d = dockPlatform(env) {
                // nie hinter das Dock – am Rand davor wartet sie
                let span = dockSpan(d, env)
                if span.contains(goal) { goal = cat.x < span.lowerBound + 1 ? span.lowerBound - 2 : span.upperBound + 2 }
            }
            _ = moveToward(goal, maxSpeed: 250 + 70 * pers.activity, dt: dt)
            p.stand = 1
            crouchTimer = 0
        } else {
            cat.facing = dir
            p.stand = 0.25                                       // Popo wackelt …
            crouchTimer += dt
            if crouchTimer > 0.4 {
                batTimer = 0.45                                  // … und Sprung!
                crouchTimer = 0
                laserPounces += 1
                cat.energy -= 0.6
            }
        }
    }

    func updateButterfly(_ p: inout Pose, hop: inout CGFloat, dt: CGFloat) {
        let e = elapsed
        let f = cat.facing
        var pos = P(f * (40 + 14 * sin(e * 1.3)), 88 + 12 * sin(e * 2.1))
        var alpha: CGFloat = min(1, e * 2)
        p.tailEnergy = 0.9
        p.eyeOpen = 1
        lookTarget = P(0.7, 0.8)
        if e < 2.2 {
            p.headTilt = sin(e * 1.3) * 0.15
        } else if e < 3.4 {
            p.stand = 0.3                                // anpirschen, Popo wackelt
            p.headTilt = 0
        } else if e < 4.0 {
            let k = (e - 3.4) / 0.6
            hop = 34 * sin(.pi * k)
            p.stand = 1
            p.paw = 1
            pos.y += 70 * k                              // entwischt!
            pos.x += f * 25 * k
            alpha = 1 - k * 0.5
        } else {
            if !flag {
                flag = true
                onEffect?(.earTwitch)
            }
            p.headTilt = 0.22                            // „Hä? Wo ist er hin?“
            lookTarget = P(0.4, 1)
            let k = min(1, (e - 4.0) / 1.2)
            pos = P(f * (65 + 30 * k), 158 + 20 * k)
            alpha = 0.5 * (1 - k)
        }
        butterfly = alpha > 0.02 ? (pos, alpha) : nil
        if elapsed > duration { startIdle(watch: false) }
    }

    func checkStartle(_ env: Environment) {
        guard startleCooldown <= 0, pers.courage < 0.7, let b = ball(env) else { return }
        switch activity {
        case .idle, .groom, .lounge, .purr, .walk: break
        default: return
        }
        let dx = b.x - cat.x
        let approaching = dx * b.vx < 0
        guard approaching, abs(b.vx) > 220, abs(dx) < 110 * env.scale else { return }
        startleCooldown = 15
        if CGFloat.random(in: 0...1) < 0.85 - pers.courage {
            cat.facing = dx > 0 ? 1 : -1
            start(.startle, duration: 1.3)
            onEffect?(.startle)
        }
    }

    func countPlay(_ toy: String) {
        let n = (cat.stats.toyPlays[toy] ?? 0) + 1
        cat.stats.toyPlays[toy] = n
        if n >= 5 { cat.remember(.favoriteToy, text: "Das erste Lieblingsspielzeug: \(toy)") }
    }
}
