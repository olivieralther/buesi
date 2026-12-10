import CoreGraphics
import Foundation

/// Köpfeln: am ruhenden Mauszeiger schmusen
extension BehaviorEngine {

    /// Mauszeiger ruht unten bei ihr – auf Kopfhöhe, gleich vor ihr.
    func mouseAtHeadHeight(_ env: Environment) -> Bool {
        let s = env.scale
        let dy = env.mouse.y - env.groundY
        return dy > 25 * s && dy < 95 * s && env.mouse.x > env.minX - 20 && env.mouse.x < env.maxX + 20
    }

    func rubTargetOK(_ env: Environment) -> Bool {
        let head = cat.x + cat.facing * 25 * env.scale
        return mouseAtHeadHeight(env) && abs(env.mouse.x - head) < 40 * env.scale && env.userIdle > 0.6
    }

    /// Ruht der Mauszeiger neben ihr, kommt sie manchmal und reibt den Kopf daran.
    func checkRub(_ env: Environment, dt: CGFloat) {
        rubCooldown -= dt
        guard rubCooldown <= 0, env.onFloor, env.userIdle > 1.2, mouseAtHeadHeight(env),
              abs(env.mouse.x - cat.x) < 260 * env.scale else { return }
        switch activity {
        case .idle, .lounge, .groom, .purr, .hide: break
        default: return
        }
        rubCooldown = .random(in: 30...80)
        guard CGFloat.random(in: 0...1) < 0.45 + cat.affection / 200 + pers.affection * 0.25 else { return }
        let side: CGFloat = env.mouse.x >= cat.x ? 1 : -1
        startWalk(to: env.mouse.x - side * 25 * env.scale, run: false, env: env, purpose: .rub)
        happyWalk = true
    }

    func updateRub(_ p: inout Pose, dt: CGFloat, env: Environment) {
        p.stand = 0.8
        p.happy = 1
        p.eyeOpen = 0
        p.tailHook = 1
        p.tailEnergy = 0.7
        p.headTilt = 0.22 + 0.16 * sin(elapsed * 4.5)          // Köpfchen reiben
        transitionSpeed = 5
        cat.facing = env.mouse.x >= cat.x ? 1 : -1
        heartTimer -= dt
        if heartTimer <= 0 { heartTimer = 0.9; onEffect?(.heart) }
        purrTimer -= dt
        if purrTimer <= 0 { purrTimer = 1.6; onEffect?(.purr) }
        cat.affection += 0.15 * dt
        // Maus weggezogen → war schön, vorbei
        if elapsed > duration || (env.userIdle < 0.15 && elapsed > 0.8) || !mouseAtHeadHeight(env) {
            startIdle(watch: true)
        }
    }
}
