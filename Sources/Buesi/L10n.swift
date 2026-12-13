import Foundation

/// Zwei Sprachen: Englisch und Deutsch.
/// Standard: wie das System (Deutsch, wenn die bevorzugte Sprache Deutsch oder Schweizerdeutsch ist,
/// sonst Englisch). Im Menü unter „Sprache“ fest einstellbar.
enum L10n {
    enum Lang: String { case en, de }

    /// Was das System vorschlägt
    static let systemLang: Lang = {
        let first = (Locale.preferredLanguages.first ?? "en").lowercased()
        return first.hasPrefix("de") || first.hasPrefix("gsw") ? .de : .en
    }()

    private static let forced = ProcessInfo.processInfo.environment["BUESI_LANG"].map { $0.hasPrefix("en") ? Lang.en : .de }

    /// Aktuelle Sprache: Umgebungsvariable (Tests) > Einstellung > System
    static var lang: Lang { forced ?? Settings.language ?? systemLang }

    /// Für Datumsangaben
    static var locale: Locale {
        if lang == .de { return Locale(identifier: "de_CH") }
        return Locale.current.identifier.hasPrefix("en") ? Locale.current : Locale(identifier: "en_GB")
    }
}

extension L10n {
    /// Wird gesendet, wenn die Sprache im Menü umgestellt wird
    static let changed = Notification.Name("BuesiLanguageChanged")
}

/// Text in beiden Sprachen – Englisch zuerst.
@inline(__always) func tr(_ en: String, _ de: String) -> String {
    L10n.lang == .en ? en : de
}

/// Spielzeug- und Spielnamen werden intern (Statistik, Erinnerungen) auf Hochdeutsch gespeichert.
/// Hier die Anzeige dazu.
enum ToyNames {
    static func display(_ key: String) -> String {
        if let k = DesktopItem.Kind.allCases.first(where: { DesktopItem.title($0) == key }) { return DesktopItem.displayTitle(k) }
        switch key {
        case "Laserpunkt": return tr("Laser dot", "Laserpunkt")
        case "Federangel": return tr("Feather wand", "Federangel")
        case "Schmetterling": return tr("Butterfly", "Schmetterling")
        default: return key
        }
    }
}

extension Memory {
    /// Anzeige in der aktuellen Sprache (gespeichert ist der hochdeutsche Text)
    var displayText: String {
        guard let k = MemoryKind(rawValue: id) else { return text }
        if k == .favoriteToy, let r = text.range(of: ": ") {
            return k.text + ": " + ToyNames.display(String(text[r.upperBound...]))
        }
        return k.text
    }
}
