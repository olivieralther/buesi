import AppKit

/// Adoption: Name und Fell – beides wird nur einmal gewählt.
final class NameWindow: NSObject, NSWindowDelegate, NSTextFieldDelegate {
    private let window: NSWindow
    private let field = NSTextField()
    private let completion: (String, CoatVariant) -> Void
    private let coatPopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let image = NSImageView()
    private var finished = false
    private var label = NSTextField(wrappingLabelWithString: "")
    private let ok = NSButton(title: "", target: nil, action: nil)

    init(completion: @escaping (String, CoatVariant) -> Void) {
        self.completion = completion
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 360, height: 300),
                          styleMask: [.titled, .closable], backing: .buffered, defer: false)
        super.init()
        window.isReleasedWhenClosed = false
        window.delegate = self

        image.image = Self.catPortrait()
        image.imageScaling = .scaleProportionallyUpOrDown
        coatPopup.target = self
        coatPopup.action = #selector(coatChanged)

        label.alignment = .center
        label.font = .systemFont(ofSize: 13)

        field.stringValue = "Büsi"
        field.placeholderString = "Name"
        field.alignment = .center
        field.font = .systemFont(ofSize: 15)
        field.delegate = self

        ok.target = self
        ok.action = #selector(confirm)
        ok.keyEquivalent = "\r"
        ok.bezelStyle = .rounded

        let stack = NSStackView(views: [image, label, field, coatPopup, ok])
        stack.orientation = .vertical
        stack.alignment = .centerX
        stack.spacing = 12
        stack.edgeInsets = NSEdgeInsets(top: 16, left: 28, bottom: 20, right: 28)
        stack.translatesAutoresizingMaskIntoConstraints = false
        window.contentView = stack

        NSLayoutConstraint.activate([
            image.widthAnchor.constraint(equalToConstant: 180),
            image.heightAnchor.constraint(equalToConstant: 140),
            label.widthAnchor.constraint(equalToConstant: 300),
            field.widthAnchor.constraint(equalToConstant: 200),
        ])
        relabel()
    }

    /// Texte in der aktuellen Sprache (auch nach dem Umstellen im Menü)
    func relabel() {
        window.title = tr("Welcome", "Willkommen")
        label.stringValue = tr("A little cat would like to move in with you.\nWhat should she be called?",
                               "Eine kleine Katze möchte bei dir einziehen.\nWie soll sie heissen?")
        ok.title = tr("Adopt", "Adoptieren")
        let sel = max(0, coatPopup.indexOfSelectedItem)
        coatPopup.removeAllItems()
        for v in CoatVariant.allCases { coatPopup.addItem(withTitle: tr("Coat: \(v.title)", "Fell: \(v.title)")) }
        coatPopup.selectItem(at: sel)
    }

    private var selectedCoat: CoatVariant {
        CoatVariant.allCases[max(0, coatPopup.indexOfSelectedItem)]
    }

    @objc private func coatChanged() {
        image.image = Self.catPortrait(coat: selectedCoat)
    }

    func show() {
        NSApp.activate(ignoringOtherApps: true)
        window.center()
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(field)
        field.selectText(nil)
    }

    private var trimmedName: String? {
        let n = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        return n.isEmpty ? nil : String(n.prefix(24))
    }

    @objc private func confirm() {
        guard let name = trimmedName else { NSSound.beep(); return }
        finish(name)
        window.close()
    }

    /// Schliessen heisst auch „ja“ – die Katze zieht trotzdem ein.
    func windowWillClose(_ notification: Notification) {
        finish(trimmedName ?? "Büsi")
    }

    private func finish(_ name: String) {
        guard !finished else { return }
        finished = true
        completion(name, selectedCoat)
    }

    /// Büsi sitzend, als Bild für das Fenster (wahlweise mit anderem Fell).
    static func catPortrait(coat: CoatVariant? = nil, size: NSSize = NSSize(width: 180, height: 140)) -> NSImage {
        NSImage(size: size, flipped: false) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            let saved = Palette.coat
            if let c = coat { Palette.coat = c.coat }
            defer { Palette.coat = saved }
            let k = rect.width / 180
            ctx.translateBy(x: rect.midX, y: 6 * k)
            ctx.scaleBy(x: k, y: k)
            var p = Pose()
            p.headTilt = 0.12
            CatRenderer.draw(ctx, pose: p, anim: AnimState())
            if k > 0.5 { CatRenderer.drawHeart(ctx, at: P(36, 100), size: 10, alpha: 1) }
            return true
        }
    }
}
