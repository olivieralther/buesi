import Foundation
import CoreGraphics

/// Halsband-Varianten
enum CollarStyle: String, CaseIterable {
    case none, swiss, bell, bow, tag

    var title: String {
        switch self {
        case .none: return tr("No collar", "Kein Halsband")
        case .swiss: return tr("Swiss collar", "Schweizer Halsband")
        case .bell: return tr("Little bell", "Glöckchen")
        case .bow: return tr("Bow", "Schleife")
        case .tag: return tr("Name tag", "Namensschild")
        }
    }
}

/// Bewusst fast keine Einstellungen: Büsi soll einfach da sein.
enum Settings {
    private static let d = UserDefaults.standard

    /// Feste Grösse und Lautstärke – gut gewählt statt einstellbar.
    static let scale: CGFloat = 1
    static let volume: Float = 0.2

    /// Abgenommener Partyhut, z. B. "party-2026-12-31" – gilt nur für diesen Tag
    static var hatOff: String? { get { d.string(forKey: "hatOff") } set { d.set(newValue, forKey: "hatOff") } }
    /// Abgenommenes Feiertags-Accessoire, z. B. "easter-2027" – gilt für diesen Feiertag in diesem Jahr
    static var holidayOff: String? { get { d.string(forKey: "holidayOff") } set { d.set(newValue, forKey: "holidayOff") } }
    /// Sprache – nil = wie das System
    static var language: L10n.Lang? {
        get { d.string(forKey: "language").flatMap(L10n.Lang.init) }
        set { d.set(newValue?.rawValue, forKey: "language") }
    }

    /// Halsband – anfangs keins (früher nur ein/aus fürs Schweizer Halsband)
    static var collar: CollarStyle {
        get { d.string(forKey: "collarStyle").flatMap(CollarStyle.init) ?? (d.bool(forKey: "collar") ? .swiss : .none) }
        set { d.set(newValue.rawValue, forKey: "collarStyle") }
    }
    /// Eigene Wahl zur Weihnachtsmütze für ein Jahr, z. B. "on-2026" / "off-2026".
    /// Ohne Wahl trägt Büsi sie von selbst in der Weihnachtszeit.
    static var santa: String? { get { d.string(forKey: "santa") } set { d.set(newValue, forKey: "santa") } }
    /// Bildschirm, auf dem Büsi bleibt (Display-ID) – nil = wandert über alle
    static var screenID: Int? {
        get { d.object(forKey: "screenID") as? Int }
        set { d.set(newValue, forKey: "screenID") }
    }
    /// Einmalig: Einstellungen aus der alten Kennung (local.hobby.buesi, vor 1.0) übernehmen.
    static func migrateOldSettings() {
        // Vor den Accessoires hiess „Weihnachtsmütze abgenommen“ hatOff = "santa-<jahr>"
        if let off = hatOff, off.hasPrefix("santa-") {
            if santa == nil { santa = "off-" + off.dropFirst(6) }
            hatOff = nil
        }
        guard !d.bool(forKey: "migratedOldID"), let old = UserDefaults(suiteName: "local.hobby.buesi") else { return }
        for key in ["screenID", "soundEnabled", "lastGreetDay", "birthdayGiftYear"] where d.object(forKey: key) == nil {
            if let v = old.object(forKey: key) { d.set(v, forKey: key) }
        }
        // Mütze damals für diese Saison abgenommen → als eigene Wahl übernehmen
        if let off = old.string(forKey: "hatOff"), off.hasPrefix("santa-"), d.object(forKey: "santa") == nil {
            d.set("off-" + off.dropFirst(6), forKey: "santa")
        }
        d.set(true, forKey: "migratedOldID")
    }

    static var soundEnabled: Bool {
        get { d.object(forKey: "soundEnabled") as? Bool ?? false }   // anfangs still
        set { d.set(newValue, forKey: "soundEnabled") }
    }
}
