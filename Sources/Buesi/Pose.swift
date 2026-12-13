import CoreGraphics

// MARK: - Kleine Mathe-Helfer

@inline(__always) func lerp(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat { a + (b - a) * t }

@inline(__always) func lerp(_ a: CGPoint, _ b: CGPoint, _ t: CGFloat) -> CGPoint {
    CGPoint(x: lerp(a.x, b.x, t), y: lerp(a.y, b.y, t))
}

@inline(__always) func clamp(_ v: CGFloat, _ lo: CGFloat, _ hi: CGFloat) -> CGFloat { min(hi, max(lo, v)) }

@inline(__always) func P(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

/// Exponentielles Annähern, unabhängig von der Framerate.
@inline(__always) func approach(_ current: CGFloat, _ target: CGFloat, speed: CGFloat, dt: CGFloat) -> CGFloat {
    lerp(current, target, 1 - exp(-speed * dt))
}

// MARK: - Pose

/// Kontinuierliche Körperparameter. Das Verhalten setzt eine Ziel-Pose,
/// die dargestellte Pose gleitet weich dorthin – so entstehen fliessende Übergänge.
struct Pose {
    var stand: CGFloat = 0       // 0 = sitzen, 1 = stehen/laufen
    var curl: CGFloat = 0        // 0..1 eingerollt liegen (schlafen)
    var stretch: CGFloat = 0     // 0..1 Strecken (Vorderbeine nach vorn)
    var held: CGFloat = 0        // 0..1 hochgehoben, Pfoten hängen
    var eat: CGFloat = 0         // 0..1 Kopf runter zum Napf
    var paw: CGFloat = 0         // 0..1 Vorderpfote nach vorn (Ball schlagen)
    var groom: CGFloat = 0       // 0..1 Pfote zum Mund, putzen
    var arch: CGFloat = 0        // 0..1 Katzenbuckel (erschrocken)
    var eyeOpen: CGFloat = 1     // 0 = zu, 1 = offen
    var happy: CGFloat = 0       // geschlossene Augen als ^^ statt ‿‿
    var yawn: CGFloat = 0        // Mund offen
    var headTilt: CGFloat = 0    // Kopf schief legen (rad)
    var headDrop: CGFloat = 0    // Kopf sinkt beim Dösen
    var tailEnergy: CGFloat = 0.4
    var knead: CGFloat = 0       // 0..1 Milchtritt mit den Vorderpfoten
    var belly: CGFloat = 0       // 0..1 auf dem Rücken, Bauch nach oben
    var loaf: CGFloat = 0        // 0..1 Brotlaib: Pfoten eingezogen
    var tailHook: CGFloat = 0    // 0..1 Schwanz als Fragezeichen (freut sich)
    var climb: CGFloat = 0       // 0..1 senkrecht an einer Fensterkante hochklettern

    mutating func approach(_ t: Pose, speed: CGFloat, dt: CGFloat) {
        let k = 1 - exp(-speed * dt)
        let kEyes = 1 - exp(-max(speed, 6) * dt)
        stand = lerp(stand, t.stand, k)
        curl = lerp(curl, t.curl, k)
        stretch = lerp(stretch, t.stretch, k)
        held = lerp(held, t.held, 1 - exp(-12 * dt))
        eat = lerp(eat, t.eat, k)
        paw = lerp(paw, t.paw, 1 - exp(-18 * dt))
        groom = lerp(groom, t.groom, 1 - exp(-5 * dt))
        arch = lerp(arch, t.arch, 1 - exp(-14 * dt))
        eyeOpen = lerp(eyeOpen, t.eyeOpen, kEyes)
        happy = lerp(happy, t.happy, kEyes)
        yawn = lerp(yawn, t.yawn, 1 - exp(-4 * dt))
        headTilt = lerp(headTilt, t.headTilt, 1 - exp(-3 * dt))
        headDrop = lerp(headDrop, t.headDrop, 1 - exp(-1.5 * dt))
        tailEnergy = lerp(tailEnergy, t.tailEnergy, 1 - exp(-2 * dt))
        knead = lerp(knead, t.knead, 1 - exp(-6 * dt))
        belly = lerp(belly, t.belly, 1 - exp(-1.6 * dt))
        loaf = lerp(loaf, t.loaf, 1 - exp(-2.5 * dt))
        tailHook = lerp(tailHook, t.tailHook, 1 - exp(-4 * dt))
        climb = lerp(climb, t.climb, 1 - exp(-10 * dt))
    }
}

/// Kurzlebige Animationsdetails, die nicht vom Verhalten, sondern vom „Körper“ selbst kommen.
struct AnimState {
    var time: CGFloat = 0
    var walkPhase: CGFloat = 0
    var gait: CGFloat = 0          // Amplitude der Laufbewegung
    var blink: CGFloat = 0         // 0..1 Lid geschlossen
    var look = CGPoint.zero        // Blickrichtung (-1..1)
    var earL: CGFloat = 0
    var earR: CGFloat = 0
    var facing: CGFloat = 1        // dargestellte Blickrichtung (-1..1, weich)
    var groundLift: CGFloat = 0    // steht erhöht (z. B. im Katzenbett), Einheiten
    var hop: CGFloat = 0           // Sprunghöhe über dem Untergrund, Einheiten
    var hat: Hat = .none           // Weihnachtsmütze, Partyhut …
    var collar: CollarStyle = .swiss
    var initial = "B"              // Anfangsbuchstabe fürs Namensschild
    var airborne: CGFloat = 0      // 0..1 mitten im Sprung (Schatten ausblenden)
    var blep: CGFloat = 0          // 0..1 Zungenspitze guckt raus
    // Phasen werden Bild für Bild aufsummiert: sin(time × Tempo) springt, sobald sich das Tempo ändert
    // (bei grossem time schon minimal) – das liess den Schwanz beim Hinsetzen/Aufstehen zappeln.
    var tailPhase: CGFloat = 0
    var breathPhase: CGFloat = 0
}
