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

    var text: String {
        switch self {
        case .firstDay: return "Der erste gemeinsame Tag"
        case .firstWeek: return "Die erste gemeinsame Woche"
        case .firstPurr: return "Das erste Schnurren"
        case .firstGift: return "Das erste Geschenk"
        case .favoriteToy: return "Das erste Lieblingsspielzeug"
        case .firstBirthday: return "Der erste gemeinsame Geburtstag"
        }
    }
}

enum Season { case spring, summer, autumn, winter }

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

    static func hat(adopted: Date, _ d: Date = Date()) -> Hat {
        if isBirthday(adopted: adopted, d) || isNewYear(d) { return .party }
        if isChristmas(d) { return .santa }
        return .none
    }

}
