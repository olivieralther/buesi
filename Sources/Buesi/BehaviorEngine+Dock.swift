import CoreGraphics
import Foundation

/// Das Dock als Stufe: seitlich hinauf, darüber laufen, an einem Ende hinunter
extension BehaviorEngine {

    func dockPlatform(_ env: Environment) -> Platform? {
        env.platforms.first { $0.id == DesktopWorld.dockID }
    }

    /// Bodenbereich hinter dem Dock – dort steht sie nie.
    func dockSpan(_ d: Platform?, _ env: Environment) -> ClosedRange<CGFloat> {
        guard let d = d else { return 0...0 }
        return (d.minX - 6 * env.scale)...(d.maxX + 6 * env.scale)
    }

    /// Neben dem Dock auf dem Boden landen – auf der gewünschten Seite, wenn dort Platz ist.
    func dockLanding(_ d: Platform, _ env: Environment, left wantLeft: Bool) -> (x: CGFloat, left: Bool) {
        let span = dockSpan(d, env), s = env.scale
        let lx = span.lowerBound - 30 * s, rx = span.upperBound + 30 * s
        let leftOK = lx >= env.floorMinX, rightOK = rx <= env.floorMaxX
        let left = wantLeft ? (leftOK || !rightOK) : (!rightOK && leftOK)
        return (clamp(left ? lx : rx, env.floorMinX, env.floorMaxX), left)
    }

    /// Oben auf dem Dock: bis zum Ziel laufen – oder ans andere Ende und wieder hinunter.
    func continueOnDock(_ env: Environment) {
        guard let w = pendingWalk, let d = dockPlatform(env) else { pendingWalk = nil; startIdle(); return }
        let s = env.scale
        if w.x > d.minX + 20 * s && w.x < d.maxX - 20 * s {
            pendingWalk = nil
            startWalk(to: w.x, run: w.run, env: env, purpose: w.purpose, direct: true)
        } else if dockLanding(d, env, left: w.x < cat.x).left != (w.x < cat.x) {
            // auf dieser Seite ist kein Boden – dann eben oben bleiben
            pendingWalk = nil
            startWalk(to: clamp(w.x, d.minX + 22 * s, d.maxX - 22 * s), run: w.run, env: env, purpose: w.purpose, direct: true)
        } else {
            let end = w.x >= cat.x ? d.maxX - 22 * s : d.minX + 22 * s
            startWalk(to: end, run: w.run, env: env, purpose: .dockDown, unclamped: true, direct: true)
        }
    }

    /// Steht sie (z. B. nach dem Absetzen) am Boden hinter dem Dock, hüpft sie gleich hinauf.
    func checkBehindDock(_ env: Environment) {
        guard env.onFloor, !isBusy, purpose != .dockUp, let d = dockPlatform(env) else { return }
        let span = dockSpan(d, env)
        guard cat.x > span.lowerBound + 4, cat.x < span.upperBound - 4 else { return }
        afterLanding = nil
        startJump(to: P(clamp(cat.x, d.minX + 20 * env.scale, d.maxX - 20 * env.scale), d.y), id: d.id, env: env)
    }
}
