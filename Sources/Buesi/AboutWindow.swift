import AppKit

/// „Über Büsi“: wer sie ist, seit wann ihr zusammen seid und was ihr erlebt habt.
final class AboutWindow: NSObject {
    private let window: NSWindow
    private let cat: Cat

    init(cat: Cat) {
        self.cat = cat
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 340, height: 360),
                          styleMask: [.titled, .closable], backing: .buffered, defer: false)
        super.init()
        window.isReleasedWhenClosed = false
    }

    func show() {
        rebuild()
        NSApp.activate(ignoringOtherApps: true)
        window.center()
        window.makeKeyAndOrderFront(nil)
    }

    /// Entwickler-Hilfe: Fensterinhalt als Bild (für `--snapshot`).
    func image() -> NSBitmapImageRep? {
        rebuild()
        guard let v = window.contentView, let rep = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { return nil }
        v.cacheDisplay(in: v.bounds, to: rep)
        return rep
    }

    private func rebuild() {
        let c = cat
        window.title = "Über \(c.name)"

        let image = NSImageView(image: NameWindow.catPortrait())
        image.imageScaling = .scaleProportionallyUpOrDown

        let df = DateFormatter()
        df.locale = Locale(identifier: "de_CH")
        df.dateStyle = .long
        let days = c.daysTogether
        var rows: [NSView] = [
            image,
            label(c.name, size: 24, weight: .bold),
            label("Bei dir seit \(df.string(from: c.adoptedAt))", size: 12, color: .secondaryLabelColor),
            label("\(days) \(days == 1 ? "gemeinsamer Tag" : "gemeinsame Tage")", size: 12, color: .secondaryLabelColor),
        ]

        if !c.memories.isEmpty {
            rows.append(spacer(10))
            let short = DateFormatter()
            short.locale = Locale(identifier: "de_CH")
            short.dateFormat = "d. MMM yyyy"
            for m in c.memories.sorted(by: { ($0.date ?? .distantPast) < ($1.date ?? .distantPast) }) {
                rows.append(memoryRow(m.date.map { short.string(from: $0) } ?? "Ganz am Anfang", m.text))
            }
        }

        rows.append(spacer(8))
        let links = NSStackView(views: [linkButton("buesi.app", #selector(openSite)),
                                        linkButton("🐟 Leckerli spendieren", #selector(openTreat))])
        links.spacing = 14
        rows.append(links)

        let stack = NSStackView(views: rows)
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 6
        stack.edgeInsets = NSEdgeInsets(top: 14, left: 24, bottom: 22, right: 24)
        window.contentView = stack
        NSLayoutConstraint.activate([
            stack.widthAnchor.constraint(equalToConstant: Self.width + 48),
            image.widthAnchor.constraint(equalToConstant: 150),
            image.heightAnchor.constraint(equalToConstant: 117),
        ])
        stack.layoutSubtreeIfNeeded()
        window.setContentSize(stack.fittingSize)
    }

    private static let width: CGFloat = 330

    /// Öffnet die Webseite im Browser (die App selbst geht nie ins Internet).
    @objc private func openSite() { open("https://buesi.app") }
    @objc private func openTreat() { open("https://buesi.app/#leckerli") }
    private func open(_ s: String) { if let url = URL(string: s) { NSWorkspace.shared.open(url) } }

    private func linkButton(_ title: String, _ action: Selector) -> NSButton {
        let b = NSButton(title: title, target: self, action: action)
        b.isBordered = false
        b.contentTintColor = .linkColor
        b.font = .systemFont(ofSize: 12)
        return b
    }

    private func label(_ text: String, size: CGFloat, weight: NSFont.Weight = .regular, color: NSColor = .labelColor) -> NSTextField {
        let l = NSTextField(labelWithString: text)
        l.font = .systemFont(ofSize: size, weight: weight)
        l.textColor = color
        l.alignment = .center
        return l
    }

    private func spacer(_ h: CGFloat) -> NSView {
        let v = NSView()
        v.heightAnchor.constraint(equalToConstant: h).isActive = true
        return v
    }

    private func memoryRow(_ date: String, _ text: String) -> NSView {
        let d = NSTextField(labelWithString: date)
        d.font = .systemFont(ofSize: 11)
        d.textColor = .secondaryLabelColor
        let heart = NSTextField(labelWithString: "♥")
        heart.font = .systemFont(ofSize: 11)
        heart.textColor = NSColor(calibratedRed: 0.95, green: 0.45, blue: 0.55, alpha: 1)
        let t = NSTextField(wrappingLabelWithString: text)
        t.font = .systemFont(ofSize: 12)
        t.isSelectable = false
        let row = NSStackView(views: [heart, t, d])
        row.spacing = 6
        row.alignment = .firstBaseline
        row.widthAnchor.constraint(equalToConstant: Self.width).isActive = true
        t.setContentHuggingPriority(.defaultLow, for: .horizontal)
        t.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        d.setContentHuggingPriority(.required, for: .horizontal)
        return row
    }
}
