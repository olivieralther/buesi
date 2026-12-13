import CoreGraphics
import Foundation

/// Besondere Ereignisse und Bildschirmwechsel
extension BehaviorEngine {

    func startSpecial(_ env: Environment) {
        let giftOK = cat.affection > 35 && !(world?.hasGift ?? true)
        let sc = env.scale
        let mouseLow = env.mouse.y - env.groundY < 110 * sc && env.mouse.y >= env.groundY - 10
            && abs(env.mouse.x - cat.x) < 700 * sc && env.mouse.x > env.minX && env.mouse.x < env.maxX
        let seasonButterfly: CGFloat = env.season == .spring ? 2.5 : env.season == .winter ? 1.2 : 1   // im Winter: Schneeflocken
        let frontOK = climbCandidates(env).contains { $0.isFront } && env.userIdle < 20
        let s: Special = pick([
            (.tailChase, 0.3 + pers.playfulness),
            (.zoomies, cat.energy > 60 ? 0.2 + pers.activity : 0.05),
            (.butterfly, (0.5 + pers.curiosity) * seasonButterfly),
            (.hide, 0.3 + pers.cheekiness * 0.5 + (1 - pers.courage) * 0.5),
            (.gift, giftOK ? 0.02 * (0.5 + pers.affection) : 0),
            (.sniff, mouseLow && env.userIdle > 1.5 ? 0.6 + pers.curiosity : 0),
            (.peek, env.hideSpots.isEmpty ? 0 : (0.6 + pers.cheekiness * 0.6 + (1 - pers.courage) * 0.4) * (env.userIdle < 60 ? 1.5 : 1)),
            (.dock, dockPlatform(env) != nil ? 0.25 : 0),
            (.scratch, treePlatform(env) != nil ? 0.9 + pers.playfulness * 0.6 : 0),
            (.visit, frontOK ? 0.5 + pers.cheekiness * 0.6 + pers.affection * 0.4 : 0),
            (.widget, env.onWidget || widgetTarget(env) != nil ? (0.6 + pers.cheekiness * 0.7 + pers.curiosity * 0.3) * (env.onWidget ? 2 : 1) : 0),
        ])
        startSpecial(s, env: env)
    }

    func startSpecial(_ s: Special, env: Environment) {
        switch s {
        case .tailChase:
            start(.tailChase, duration: .random(in: 2.5...4.5))
        case .zoomies:
            zoomLegs = Int.random(in: 1...3)
            let far = cat.x < (env.minX + env.maxX) / 2 ? env.maxX : env.minX
            startWalk(to: far, run: true, env: env, purpose: .zoom)
        case .butterfly:
            start(.butterfly, duration: 6.5)
        case .hide:
            let left = cat.x - env.screenMinX < env.screenMaxX - cat.x
            let x = left ? env.screenMinX - 14 * env.scale : env.screenMaxX + 14 * env.scale
            startWalk(to: x, run: false, env: env, purpose: .hide, unclamped: true)
        case .gift:
            let x = clamp(env.mouse.x, env.minX, env.maxX)
            startWalk(to: x, run: false, env: env, purpose: .gift)
        case .sniff:
            let side: CGFloat = env.mouse.x >= cat.x ? 1 : -1
            startWalk(to: env.mouse.x - side * 34 * env.scale, run: false, env: env, purpose: .sniff)
        case .peek:
            guard env.onFloor else { descend(env) { [weak self] e in self?.startSpecial(.peek, env: e) }; return }
            guard let sp = env.hideSpots.min(by: { abs($0.edgeX - cat.x) < abs($1.edgeX - cat.x) }) else { startIdle(); return }
            peekSpot = sp
            peekRounds = pick([(1, 1), (2, 1.4), (3, 1), (4, 0.5)])
            startWalk(to: sp.edgeX - sp.dir * 70 * env.scale, run: false, env: env, purpose: .peekIn)
        case .dock:
            goSpot(.dock, Bool.random() ? .lounge : .sleep, env)
        case .scratch:
            goScratch(env)
        case .widget:
            goWidgetPeek(env)
        case .visit:
            // Setzt sich frech oben auf dein aktives Fenster und schaut dir zu.
            guard let pl = climbCandidates(env).first(where: { $0.isFront }) else { startIdle(); return }
            goClimb(pl, env: env) { [weak self] e in
                guard let self = self else { return }
                self.start(.lounge, duration: .random(in: 25...70))
                self.watchingMouse = true
            }
        }
    }

    func giftVariant(_ env: Environment) -> Int {
        if env.holiday == .easter && CGFloat.random(in: 0...1) < 0.8 { return 3 }     // Osterei
        switch env.season {
        case .spring: return CGFloat.random(in: 0...1) < 0.6 ? 1 : Int.random(in: 0...2)     // Blume
        case .autumn: return CGFloat.random(in: 0...1) < 0.6 ? 2 : Int.random(in: 0...2)     // Blatt
        default: return Int.random(in: 0...2)
        }
    }

    func startTravel(to idx: Int, env: Environment, then: ((Environment) -> Void)? = nil) {
        guard idx != env.home, idx < env.screens.count, env.home < env.screens.count else { then?(env); return }
        if !env.onFloor {
            descend(env) { [weak self] e in self?.startTravel(to: idx, env: e, then: then) }
            return
        }
        travelTarget = idx
        afterTravel = then
        let side: CGFloat = env.screens[idx].midX >= env.screens[env.home].midX ? 1 : -1
        let x = side > 0 ? env.screenMaxX + 70 * env.scale : env.screenMinX - 70 * env.scale
        startWalk(to: x, run: CGFloat.random(in: 0...1) < pers.activity * 0.5, env: env, purpose: .travel, unclamped: true)
    }

    /// Nach dem Wechsel: vom Rand hereinspazieren.
    func enteredScreen(env: Environment) {
        afterEnter = afterTravel
        afterTravel = nil
        let fromLeft = cat.x < (env.minX + env.maxX) / 2
        let x = fromLeft ? env.minX + .random(in: 60...260) * env.scale : env.maxX - .random(in: 60...260) * env.scale
        startWalk(to: x, run: false, env: env, purpose: .enter)
    }
}
