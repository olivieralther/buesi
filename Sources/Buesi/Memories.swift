import Foundation

/// Ein gemeinsamer Moment – nur fürs Herz, ohne Punkte oder Ziele.
struct Memory: Codable {
    var id: String
    /// nil = „ganz am Anfang“ (genaues Datum unbekannt)
    var date: Date?
    var text: String
}

enum MemoryKind: String {
    case firstDay, firstWeek, firstPurr, firstGift, favoriteToy, firstBirthday

    /// So wird es gespeichert (hochdeutsch, bleibt stabil)
    var stored: String {
        switch self {
        case .firstDay: return "Der erste gemeinsame Tag"
        case .firstWeek: return "Die erste gemeinsame Woche"
        case .firstPurr: return "Das erste Schnurren"
        case .firstGift: return "Das erste Geschenk"
        case .favoriteToy: return "Das erste Lieblingsspielzeug"
        case .firstBirthday: return "Der erste gemeinsame Geburtstag"
        }
    }

    /// Anzeige
    var text: String {
        switch self {
        case .firstDay: return tr("Our first day together", "Unser erster gemeinsamer Tag")
        case .firstWeek: return tr("Our first week together", "Unsere erste gemeinsame Woche")
        case .firstPurr: return tr("The first purr", "Das erste Schnurren")
        case .firstGift: return tr("The first gift", "Das erste Geschenk")
        case .favoriteToy: return tr("The first favourite toy", "Das erste Lieblingsspielzeug")
        case .firstBirthday: return tr("Our first birthday together", "Unser erster gemeinsamer Geburtstag")
        }
    }
}

enum Season { case spring, summer, autumn, winter }

/// Besondere Tage mit eigenem Accessoire (und manchmal eigener Überraschung)
enum Holiday: String {
    case fasnacht, valentine, easter, nationalDay, halloween, advent

    var hat: Hat? {
        switch self {
        case .fasnacht: return .mask
        case .valentine: return .bow
        case .easter: return .bunny
        case .nationalDay: return .flag
        case .halloween: return .witch
        case .advent: return nil          // Weihnachtsmütze (eigene Wahl im Menü)
        }
    }

    var hatTitle: String {
        switch self {
        case .fasnacht: return tr("Carnival mask", "Fasnachtsmaske")
        case .valentine: return tr("Valentine's bow", "Valentinsschleife")
        case .easter: return tr("Bunny ears", "Hasenohren")
        case .nationalDay: return tr("Swiss flag", "Schweizer Fähnchen")
        case .halloween: return tr("Witch hat", "Hexenhut")
        case .advent: return tr("Santa hat", "Weihnachtsmütze")
        }
    }
}

/// Kalender: Jahreszeiten und besondere Tage.
enum Calendarium {
    static func season(_ d: Date = Date()) -> Season {
        switch Calendar.current.component(.month, from: d) {
        case 3...5: return .spring
        case 6...8: return .summer
        case 9...11: return .autumn
        default: return .winter
        }
    }

    /// Weihnachtszeit: Advent bis Stephanstag
    static func isChristmas(_ d: Date = Date()) -> Bool {
        let c = Calendar.current.dateComponents([.month, .day], from: d)
        return c.month == 12 && (c.day ?? 0) <= 26
    }

    static func isNewYear(_ d: Date = Date()) -> Bool {
        let c = Calendar.current.dateComponents([.month, .day], from: d)
        return (c.month == 12 && c.day == 31) || (c.month == 1 && c.day == 1)
    }

    /// Jahrestag der Adoption (nicht am Adoptionstag selbst)
    static func isBirthday(adopted: Date, _ d: Date = Date()) -> Bool {
        let cal = Calendar.current
        let a = cal.dateComponents([.year, .month, .day], from: adopted)
        let n = cal.dateComponents([.year, .month, .day], from: d)
        return a.month == n.month && a.day == n.day && (n.year ?? 0) > (a.year ?? 0)
    }

    /// Ostersonntag (gregorianisch, anonymer Algorithmus)
    static func easter(_ year: Int) -> Date {
        let a = year % 19, b = year / 100, c = year % 100, d = b / 4, e = b % 4
        let f = (b + 8) / 25, g = (b - f + 1) / 3, h = (19 * a + b - d - g + 15) % 30
        let i = c / 4, k = c % 4, l = (32 + 2 * e + 2 * i - h - k) % 7, m = (a + 11 * h + 22 * l) / 451
        let month = (h + l - 7 * m + 114) / 31, day = (h + l - 7 * m + 114) % 31 + 1
        return Calendar.current.date(from: DateComponents(year: year, month: month, day: day)) ?? Date()
    }

    /// Feiertag, an dem Büsi etwas Besonderes trägt (Weihnachten regelt die Mütze selbst)
    static func holiday(_ d: Date = Date()) -> Holiday? {
        let cal = Calendar.current
        let c = cal.dateComponents([.year, .month, .day], from: d)
        let today = cal.startOfDay(for: d)
        let toEaster = cal.dateComponents([.day], from: today, to: easter(c.year ?? 2000)).day ?? 999
        switch (c.month ?? 0, c.day ?? 0) {
        case (2, 14): return .valentine
        case (7, 31), (8, 1): return .nationalDay
        case (10, 24...31): return .halloween
        case (12, 1...26): return .advent
        default: break
        }
        if (39...52).contains(toEaster) { return .fasnacht }     // Schmutziger Donnerstag bis Basler Fasnacht (Mittwoch)
        if (-1...2).contains(toEaster) { return .easter }        // Karfreitag bis Ostermontag
        return nil
    }

    static func hat(adopted: Date, _ d: Date = Date()) -> Hat {
        if isBirthday(adopted: adopted, d) || isNewYear(d) { return .party }
        if isChristmas(d) { return .santa }
        return .none
    }

}
