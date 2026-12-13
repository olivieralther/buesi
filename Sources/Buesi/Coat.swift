import CoreGraphics

/// Farbflecken (dreifarbig) – Position/Grösse relativ zur Körperteilgrösse.
struct Patch {
    enum Part { case body, head, haunch }
    var part: Part
    var center: CGPoint
    var size: CGSize
    var color: CGColor
}

/// Fellzeichnung einer Katzenvariante.
struct Coat {
    var fur: CGColor
    var furShade: CGColor
    var stripe: CGColor?            // nil = keine Tigerstreifen
    var outline: CGColor
    var cream: CGColor              // Brust & Bauch
    var muzzle: CGColor             // Schnauze
    var sock: CGColor               // Pfoten
    var innerEar: CGColor
    var nose: CGColor
    var whisker: CGColor
    var mouth: CGColor
    var iris: CGColor?              // nil = dunkle Knopfaugen
    var point: CGColor? = nil       // Siam: Ohren, Maske, Beine, Schwanz
    var tail: CGColor? = nil        // abweichende Schwanzfarbe
    var patches: [Patch] = []
    var blush: CGFloat = 0.32
    var pointLegs = true            // Abzeichen auch an den Beinen (Siam ja, Ragdoll nein)
    var pointMask = true            // dunkle Siam-Maske übers ganze Gesicht
    var fluffy = false              // Langhaar: Wangenbüschel, buschiger Schwanz
    var chubby: CGFloat = 0         // 0..1 rundlicher (Britisch Kurzhaar)
}

private func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(red: r, green: g, blue: b, alpha: a)
}

enum CoatVariant: String, CaseIterable, Codable {
    case ragdoll, orange, brownTabby, grey, black, white, tuxedo, calico, siamese

    var title: String {
        switch self {
        case .ragdoll: return "Ragdoll"
        case .orange: return tr("Orange tabby", "Orange getigert")
        case .brownTabby: return tr("Brown tabby", "Braun getigert")
        case .grey: return tr("British Shorthair", "Britisch Kurzhaar")
        case .black: return tr("Black", "Schwarz")
        case .white: return tr("White", "Weiss")
        case .tuxedo: return tr("Tuxedo", "Schwarz-weiss")
        case .calico: return tr("Calico", "Glückskatze")
        case .siamese: return tr("Siamese", "Siamkatze")
        }
    }

    var coat: Coat {
        switch self {
        case .ragdoll:
            let point = rgb(0.52, 0.49, 0.50)
            return Coat(fur: rgb(0.99, 0.97, 0.95), furShade: rgb(0.88, 0.86, 0.84), stripe: nil,
                        outline: rgb(0.45, 0.42, 0.43), cream: rgb(1, 1, 1), muzzle: rgb(1, 1, 1),
                        sock: rgb(1, 1, 1), innerEar: rgb(0.98, 0.72, 0.76), nose: rgb(0.94, 0.58, 0.64),
                        whisker: rgb(0.50, 0.47, 0.48, 0.5), mouth: rgb(0.45, 0.42, 0.43), iris: rgb(0.35, 0.62, 0.98),
                        point: point, tail: point,
                        patches: [
                            // Ragdoll-Gesicht: grau um die Augen, weisse Blesse in der Mitte
                            Patch(part: .head, center: P(-12, 7), size: CGSize(width: 22, height: 22), color: rgb(0.66, 0.63, 0.64)),
                            Patch(part: .head, center: P(12, 7), size: CGSize(width: 22, height: 22), color: rgb(0.66, 0.63, 0.64)),
                            Patch(part: .head, center: P(0, 21), size: CGSize(width: 40, height: 14), color: rgb(0.66, 0.63, 0.64)),
                            Patch(part: .head, center: P(0, 4), size: CGSize(width: 9, height: 30), color: rgb(0.99, 0.97, 0.95)),
                        ],
                        blush: 0.3, pointLegs: false, pointMask: false, fluffy: true)
        case .orange:
            return Coat(fur: rgb(0.97, 0.67, 0.36), furShade: rgb(0.89, 0.56, 0.27), stripe: rgb(0.86, 0.47, 0.19),
                        outline: rgb(0.50, 0.27, 0.12), cream: rgb(1.00, 0.94, 0.85), muzzle: rgb(1.00, 0.94, 0.85),
                        sock: rgb(1.00, 0.94, 0.85), innerEar: rgb(1.00, 0.74, 0.74), nose: rgb(0.93, 0.47, 0.53),
                        whisker: rgb(0.42, 0.28, 0.18, 0.5), mouth: rgb(0.50, 0.27, 0.12), iris: nil)
        case .brownTabby:
            return Coat(fur: rgb(0.68, 0.56, 0.44), furShade: rgb(0.58, 0.47, 0.36), stripe: rgb(0.34, 0.25, 0.18),
                        outline: rgb(0.27, 0.19, 0.13), cream: rgb(0.96, 0.91, 0.83), muzzle: rgb(0.96, 0.91, 0.83),
                        sock: rgb(0.96, 0.91, 0.83), innerEar: rgb(0.98, 0.72, 0.70), nose: rgb(0.80, 0.45, 0.45),
                        whisker: rgb(0.30, 0.22, 0.16, 0.5), mouth: rgb(0.27, 0.19, 0.13), iris: rgb(0.58, 0.72, 0.30))
        case .grey:
            return Coat(fur: rgb(0.55, 0.59, 0.66), furShade: rgb(0.46, 0.50, 0.57), stripe: nil,
                        outline: rgb(0.24, 0.26, 0.31), cream: rgb(0.62, 0.66, 0.72), muzzle: rgb(0.66, 0.70, 0.76),
                        sock: rgb(0.62, 0.66, 0.72), innerEar: rgb(0.86, 0.68, 0.74), nose: rgb(0.48, 0.48, 0.56),
                        whisker: rgb(0.85, 0.87, 0.90, 0.5), mouth: rgb(0.24, 0.26, 0.31), iris: rgb(0.98, 0.64, 0.18),
                        blush: 0.2, chubby: 1)
        case .black:
            return Coat(fur: rgb(0.20, 0.19, 0.22), furShade: rgb(0.13, 0.12, 0.15), stripe: nil,
                        outline: rgb(0.06, 0.05, 0.07), cream: rgb(0.25, 0.24, 0.27), muzzle: rgb(0.26, 0.25, 0.28),
                        sock: rgb(0.24, 0.23, 0.26), innerEar: rgb(0.55, 0.38, 0.44), nose: rgb(0.40, 0.28, 0.32),
                        whisker: rgb(0.85, 0.85, 0.88, 0.55), mouth: rgb(0.55, 0.50, 0.55), iris: rgb(0.45, 0.82, 0.35),
                        blush: 0.12)
        case .white:
            return Coat(fur: rgb(0.99, 0.98, 0.96), furShade: rgb(0.88, 0.87, 0.86), stripe: nil,
                        outline: rgb(0.52, 0.47, 0.46), cream: rgb(1, 1, 1), muzzle: rgb(1, 1, 1),
                        sock: rgb(1, 1, 1), innerEar: rgb(1.00, 0.74, 0.78), nose: rgb(0.96, 0.55, 0.62),
                        whisker: rgb(0.55, 0.50, 0.50, 0.5), mouth: rgb(0.52, 0.47, 0.46), iris: rgb(0.40, 0.65, 0.95))
        case .tuxedo:
            return Coat(fur: rgb(0.20, 0.19, 0.22), furShade: rgb(0.13, 0.12, 0.15), stripe: nil,
                        outline: rgb(0.06, 0.05, 0.07), cream: rgb(0.99, 0.98, 0.97), muzzle: rgb(0.99, 0.98, 0.97),
                        sock: rgb(0.99, 0.98, 0.97), innerEar: rgb(0.85, 0.58, 0.64), nose: rgb(0.95, 0.55, 0.62),
                        whisker: rgb(0.60, 0.58, 0.62, 0.6), mouth: rgb(0.35, 0.32, 0.35), iris: rgb(0.98, 0.78, 0.25),
                        blush: 0.2)
        case .calico:
            let orange = rgb(0.95, 0.62, 0.30)
            let black = rgb(0.22, 0.20, 0.21)
            return Coat(fur: rgb(0.99, 0.97, 0.94), furShade: rgb(0.89, 0.86, 0.83), stripe: nil,
                        outline: rgb(0.42, 0.30, 0.22), cream: rgb(1, 0.99, 0.97), muzzle: rgb(1, 0.99, 0.97),
                        sock: rgb(1, 0.99, 0.97), innerEar: rgb(1.00, 0.74, 0.76), nose: rgb(0.95, 0.55, 0.60),
                        whisker: rgb(0.45, 0.35, 0.28, 0.5), mouth: rgb(0.42, 0.30, 0.22), iris: rgb(0.70, 0.75, 0.25),
                        tail: orange,
                        patches: [
                            Patch(part: .body, center: P(-0.18, 0.32), size: CGSize(width: 0.55, height: 0.55), color: orange),
                            Patch(part: .body, center: P(0.22, 0.38), size: CGSize(width: 0.32, height: 0.38), color: black),
                            Patch(part: .head, center: P(-13, 12), size: CGSize(width: 26, height: 22), color: orange),
                            Patch(part: .head, center: P(15, 15), size: CGSize(width: 20, height: 17), color: black),
                            Patch(part: .haunch, center: P(0, 0.25), size: CGSize(width: 0.9, height: 0.7), color: black),
                        ])
        case .siamese:
            return Coat(fur: rgb(0.97, 0.92, 0.83), furShade: rgb(0.88, 0.81, 0.71), stripe: nil,
                        outline: rgb(0.32, 0.22, 0.16), cream: rgb(1.00, 0.97, 0.91), muzzle: rgb(0.36, 0.25, 0.19),
                        sock: rgb(0.30, 0.21, 0.16), innerEar: rgb(0.62, 0.44, 0.40), nose: rgb(0.25, 0.17, 0.14),
                        whisker: rgb(0.85, 0.80, 0.75, 0.6), mouth: rgb(0.62, 0.50, 0.44), iris: rgb(0.35, 0.62, 0.96),
                        point: rgb(0.36, 0.25, 0.19), tail: rgb(0.36, 0.25, 0.19), blush: 0.18)
        }
    }
}

/// Kleine Kopfbedeckungen zu besonderen Tagen.
enum Hat { case none, santa, party
    case bunny, witch, flag, mask, bow     // Ostern, Halloween, 1. August, Fasnacht, Valentinstag
}
