import CoreGraphics
import Foundation

/// Nur drei innere Zustände: müde, hungrig, anhänglich (alle 0…100).
struct Needs: Codable {
    var energy: CGFloat = 80
    var satiety: CGFloat = 75
    /// Wie nah sie dir ist – wächst mit gemeinsamer Zeit und Streicheln.
    var affection: CGFloat = 20

    init() {}

    private enum CodingKeys: String, CodingKey { case energy, satiety, affection, trust }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        energy = try c.decodeIfPresent(CGFloat.self, forKey: .energy) ?? 80
        satiety = try c.decodeIfPresent(CGFloat.self, forKey: .satiety) ?? 75
        // ältere Speicherstände: Vertrauen und Zuneigung werden eins
        let a = try c.decodeIfPresent(CGFloat.self, forKey: .affection) ?? 20
        let t = try c.decodeIfPresent(CGFloat.self, forKey: .trust) ?? 0
        affection = max(a, t)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(energy, forKey: .energy)
        try c.encode(satiety, forKey: .satiety)
        try c.encode(affection, forKey: .affection)
    }
}

/// Zähler, nur für Erinnerungen.
struct Stats: Codable {
    var pets = 0
    var gifts = 0
    var toyPlays: [String: Int] = [:]

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        pets = try c.decodeIfPresent(Int.self, forKey: .pets) ?? 0
        gifts = try c.decodeIfPresent(Int.self, forKey: .gifts) ?? 0
        toyPlays = try c.decodeIfPresent([String: Int].self, forKey: .toyPlays) ?? [:]
    }
}

/// Charakter, jeweils 0…1 – wird bei der Adoption ausgewürfelt und nie angezeigt.
/// Man lernt ihn nur kennen, indem man ihr zuschaut.
struct Personality: Codable {
    var activity: CGFloat      // gemütlich … energiegeladen
    var curiosity: CGFloat     // zurückhaltend … abenteuerlustig
    var affection: CGFloat     // unabhängig … anhänglich
    var playfulness: CGFloat   // ruhig … verspielt
    var courage: CGFloat       // schüchtern … mutig
    var cheekiness: CGFloat    // brav … frech

    static func random() -> Personality {
        func r() -> CGFloat {
            // Mitte etwas wahrscheinlicher als die Extreme
            (CGFloat.random(in: 0.08...0.92) + CGFloat.random(in: 0.08...0.92)) / 2
        }
        return Personality(activity: r(), curiosity: r(), affection: r(), playfulness: r(), courage: r(), cheekiness: r())
    }
}

/// Der innere Zustand von Büsi.
final class Cat {
    /// Bodenpunkt unter der Katze in Bildschirmkoordinaten.
    var x: CGFloat = 0
    var y: CGFloat = 0
    var vy: CGFloat = 0
    /// Fensteroberkante, auf der sie steht (Fensternummer, nil = Boden)
    var surfaceID: Int?
    /// +1 = schaut nach rechts, -1 = nach links
    var facing: CGFloat = -1

    var name = "Büsi"
    var adoptedAt = Date()
    var needs = Needs()
    var stats = Stats()
    var personality = Personality.random()
    var coat: CoatVariant = .orange {
        didSet { Palette.coat = coat.coat }
    }
    var memories: [Memory] = []
    /// Neue Erinnerung entstanden
    var onMemory: ((Memory) -> Void)?

    func hasMemory(_ k: MemoryKind) -> Bool { memories.contains { $0.id == k.rawValue } }

    /// Hält einen Moment fest (jeder nur einmal).
    func remember(_ k: MemoryKind, text: String? = nil, date: Date? = Date()) {
        guard !hasMemory(k) else { return }
        let m = Memory(id: k.rawValue, date: date, text: text ?? k.stored)
        memories.append(m)
        onMemory?(m)
    }

    var energy: CGFloat {
        get { needs.energy }
        set { needs.energy = clamp(newValue, 0, 100) }
    }
    var satiety: CGFloat {
        get { needs.satiety }
        set { needs.satiety = clamp(newValue, 0, 100) }
    }
    var affection: CGFloat {
        get { needs.affection }
        set { needs.affection = clamp(newValue, 0, 100) }
    }

    /// Gemeinsame Tage seit der Adoption (der Adoptionstag zählt als Tag 1).
    var daysTogether: Int {
        let cal = Calendar.current
        let d = cal.dateComponents([.day], from: cal.startOfDay(for: adoptedAt), to: cal.startOfDay(for: Date())).day ?? 0
        return d + 1
    }

    /// Langsame Veränderungen. Nichts fällt unter eine Wohlfühl-Grenze – Büsi kommt auch allein zurecht.
    func tick(dt: CGFloat) {
        let h = dt / 3600
        satiety = max(15, satiety - 12 * h)
        affection += 0.6 * h                    // gemeinsame Zeit
    }

    /// Nach Abwesenheit (App aus, Mac aus) geht es Büsi trotzdem gut.
    func recover(afterSeconds s: Double) {
        guard s > 60 else { return }
        energy = min(100, energy + CGFloat(s / 60) * 5)
        satiety = max(satiety, 55)
    }

    func gotPetted() {
        affection += 2
        stats.pets += 1
    }

    func apply(_ s: SaveState) {
        name = s.name
        adoptedAt = s.adoptedAt
        needs = s.needs
        stats = s.stats
        personality = s.personality ?? .random()
        coat = s.coat.flatMap(CoatVariant.init(rawValue:)) ?? .orange
        memories = (s.memories ?? []).filter { MemoryKind(rawValue: $0.id) != nil }
        remember(.firstDay, date: adoptedAt)
        if stats.pets > 0 { remember(.firstPurr, date: nil) }
        if stats.gifts > 0 { remember(.firstGift, date: nil) }
        recover(afterSeconds: Date().timeIntervalSince(s.lastSeen))
    }
}
