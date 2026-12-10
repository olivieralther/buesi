import CoreGraphics
import Foundation

/// Versteckspiel hinter Fenstern
extension BehaviorEngine {

    func peekSpotValid(_ sp: HideSpot, _ env: Environment) -> Bool {
        env.hideSpots.contains { $0.windowNumber == sp.windowNumber && abs($0.edgeX - sp.edgeX) < 4 }
    }

    func updatePeek(_ p: inout Pose, dt: CGFloat, env: Environment) {
        guard let sp = peekSpot, peekSpotValid(sp, env) else {
            // Fenster weg oder verschoben – ertappt!
            peekSpot = nil
            onEffect?(.startle)
            startIdle(watch: true)
            return
        }
        if peekHidden {
            p.stand = 0
            p.eyeOpen = 0.8
            p.tailEnergy = 0.5
        } else {
            p.eyeOpen = 1
            p.headTilt = 0.12 + 0.1 * sin(elapsed * 0.9)
            p.tailEnergy = 0.4
            updateLookAndTilt(dt: dt, env: env)
            // Maus kommt nah → manchmal schnell wieder weg (ist ja ein Spiel)
            let close = abs(env.mouse.x - sp.edgeX) < 160 * env.scale && env.mouse.y - env.groundY < 200 * env.scale
            if close && env.userIdle < 0.3 && elapsed > 0.6 && peekRounds > 0 && CGFloat.random(in: 0...1) < dt * 2.5 {
                onEffect?(.earTwitch)
                peekRounds -= 1
                startWalk(to: sp.edgeX + sp.dir * 78 * env.scale, run: true, env: env, purpose: .peekDuck, unclamped: true)
                return
            }
            if CGFloat.random(in: 0...1) < dt * 0.05 { onEffect?(.meow) }
        }
        guard elapsed > duration else { return }

        if peekHidden && peekRounds > 0 {
            peekRounds -= 1
            // Überraschung: an der anderen Kante desselben Fensters hervorgucken
            if Bool.random(), let other = env.hideSpots.first(where: { $0.windowNumber == sp.windowNumber && abs($0.edgeX - sp.edgeX) > 100 }) {
                peekSpot = other
                startWalk(to: other.edgeX + other.dir * 78 * env.scale, run: false, env: env, purpose: .peekDuck, unclamped: true)
                return
            }
            startWalk(to: sp.edgeX + sp.dir * 24 * env.scale, run: false, env: env, purpose: .peekHide, unclamped: true)
        } else if !peekHidden && peekRounds > 0 {
            startWalk(to: sp.edgeX + sp.dir * 78 * env.scale, run: Bool.random(), env: env, purpose: .peekDuck, unclamped: true)
        } else {
            // Ende: herauskommen, herausflitzen oder hinter dem Fenster einschlafen
            let out = clamp(sp.edgeX - sp.dir * 140 * env.scale, env.minX, env.maxX)
            switch pick([(0, 1.0), (1, 0.5), (2, cat.energy < 50 ? 0.6 : 0.15)]) {
            case 0: startWalk(to: out, run: false, env: env, purpose: .peekOut)
            case 1: startWalk(to: out, run: true, env: env, purpose: .peekOut)
            default:
                peekSpot = nil
                if !peekHidden {
                    startWalk(to: sp.edgeX + sp.dir * 78 * env.scale, run: false, env: env, purpose: .peekDuck, unclamped: true)
                    peekRounds = 0
                    sleepAfterDuck = true
                } else {
                    start(.sleep, duration: .random(in: 300...1200))
                }
            }
        }
    }
}
