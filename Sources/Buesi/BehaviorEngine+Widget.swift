import CoreGraphics
import Foundation

/// Hinter Desktop-Widgets abtauchen und über die Kante gucken
extension BehaviorEngine {

    /// Ganz weg: die Ohren verschwinden hinter der Oberkante
    static let sinkHidden: CGFloat = 112
    /// Nur Ohren, Augen und Nase schauen hervor
    static let sinkPeek: CGFloat = 50

    /// Ein Widget, auf das sie hinaufkommt (oder auf dem sie schon sitzt)
    func widgetTarget(_ env: Environment) -> Platform? {
        climbCandidates(env).filter { $0.isWidget && $0.maxX - $0.minX > 110 * env.scale }.randomElement()
    }

    func goWidgetPeek(_ env: Environment) {
        if env.onWidget { startDuck(env); return }
        guard let pl = widgetTarget(env) else { startIdle(); return }
        goClimb(pl, env: env) { [weak self] e in
            guard let self = self else { return }
            if e.onWidget { self.startDuck(e) } else { self.startIdle() }
        }
    }

    func startDuck(_ env: Environment) {
        duckRounds = pick([(1, 0.6), (2, 1.4), (3, 1), (4, 0.4)])
        duckHidden = true
        onEffect?(.earTwitch)
        start(.duck, duration: .random(in: 1.2...3.5))
    }

    func updateDuck(_ p: inout Pose, dt: CGFloat, env: Environment) {
        let s = env.scale
        guard env.onWidget else { startIdle(watch: true); return }
        p.tailEnergy = 0.4
        if duckHidden {
            p.eyeOpen = 0.8
            sinkTarget = Self.sinkHidden * s
        } else {
            p.eyeOpen = 1
            p.headTilt = 0.1 + 0.12 * sin(elapsed * 0.8)
            sinkTarget = Self.sinkPeek * s
            watchingMouse = true
            updateLookAndTilt(dt: dt, env: env)
            // Maus kommt nah → schnell wieder weg
            let close = hypot(env.mouse.x - cat.x, env.mouse.y - env.groundY) < 150 * s
            if close && env.userIdle < 0.3 && elapsed > 0.5 && duckRounds > 0 && CGFloat.random(in: 0...1) < dt * 3 {
                onEffect?(.earTwitch)
                duckRounds -= 1
                duckHidden = true
                start(.duck, duration: .random(in: 1.5...4))
                return
            }
            if CGFloat.random(in: 0...1) < dt * 0.04 { onEffect?(.meow) }
        }
        guard elapsed > duration else { return }

        if duckHidden && duckRounds > 0 {
            duckRounds -= 1
            // Überraschung: unsichtbar ein Stück weiterschleichen und anderswo auftauchen
            if CGFloat.random(in: 0...1) < 0.45, env.maxX - env.minX > 80 * s {
                cat.x = CGFloat.random(in: env.minX...env.maxX)
                cat.facing = Bool.random() ? 1 : -1
            }
            duckHidden = false
            start(.duck, duration: .random(in: 1.5...6))
        } else if !duckHidden && duckRounds > 0 {
            duckHidden = true
            start(.duck, duration: .random(in: 1...3.5))
        } else {
            // Ende: ganz hervorkommen und so tun, als wäre nichts gewesen
            sinkTarget = 0
            if CGFloat.random(in: 0...1) < 0.3 { onEffect?(.meow) }
            startIdle(watch: true)
        }
    }
}
