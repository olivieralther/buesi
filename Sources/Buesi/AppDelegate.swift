import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var controller: CatController?
    private var statusItem: NSStatusItem!
    private var systemEvents: SystemEventManager?
    private var nameWindow: NameWindow?
    private var aboutWindow: AboutWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)   // kein Dock-Icon, kein Hauptfenster
        Settings.migrateOldSettings()
        setupStatusItem()
        NotificationCenter.default.addObserver(forName: L10n.changed, object: nil, queue: .main) { [weak self] _ in
            self?.nameWindow?.relabel()
            self?.aboutWindow?.relabel()
        }

        if let state = Persistence.load() {
            startLife(with: state)
        } else {
            adopt()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller?.save()
    }

    // MARK: - Adoption

    private func adopt() {
        nameWindow = NameWindow { [weak self] name, coat in
            guard let self = self else { return }
            let state = SaveState(name: name, adoptedAt: Date(), lastSeen: Date(),
                                  needs: Needs(), stats: Stats(), items: [],
                                  personality: .random(), coat: coat.rawValue, memories: nil)
            Persistence.save(state)
            self.nameWindow = nil
            self.startLife(with: state)
        }
        nameWindow?.show()
    }

    private func startLife(with state: SaveState) {
        let c = CatController(state: state)
        controller = c
        systemEvents = SystemEventManager(controller: c)
        statusItem.button?.toolTip = c.cat.name
        c.makeMenu = { [weak self] in
            let m = NSMenu()
            self?.fill(m)
            return m
        }
        c.start()
    }

    // MARK: - Menüleiste

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = Self.catHeadIcon()
        statusItem.button?.toolTip = "Büsi"
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
    }

    /// Ein einziges Menü – in der Menüleiste und per Rechtsklick auf Büsi genau gleich.
    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        guard controller != nil else {
            menu.addItem(ActionItem(tr("Continue adoption …", "Adoption fortsetzen …")) { [weak self] in self?.nameWindow?.show() })
            menu.addItem(submenu(tr("Language", "Sprache"), Self.languageMenu()))
            menu.addItem(.separator())
            menu.addItem(ActionItem(tr("Quit", "Beenden")) { NSApp.terminate(nil) })
            return
        }
        fill(menu)
    }

    private func fill(_ menu: NSMenu) {
        guard let c = controller else { return }
        let n = c.cat.name

        let status = NSMenuItem(title: c.activityText, action: nil, keyEquivalent: "")
        status.isEnabled = false
        menu.addItem(status)
        menu.addItem(.separator())

        menu.addItem(ActionItem(tr("Feed", "Füttern")) { c.feed() })
        menu.addItem(ActionItem(tr("Play", "Spielen")) { c.play() })
        if c.isAsleep {
            menu.addItem(ActionItem(tr("Wake up", "Aufwecken")) { c.wake() })
        } else {
            menu.addItem(ActionItem(tr("Put to bed", "Schlafen legen")) { c.sendToSleep() })
        }
        menu.addItem(.separator())

        // Aussehen: Fell und Accessoires
        let coats = NSMenu()
        for v in CoatVariant.allCases {
            let it = ActionItem(v.title) { c.setCoat(v) }
            it.image = Self.coatIcon(v)
            it.state = c.cat.coat == v ? .on : .off
            coats.addItem(it)
        }
        let extras = NSMenu()
        let collars = NSMenu()
        for style in CollarStyle.allCases {
            collars.addItem(toggle(style.title, Settings.collar == style) { c.setCollar(style) })
            if style == .none { collars.addItem(.separator()) }
        }
        extras.addItem(submenu(tr("Collar", "Halsband"), collars))
        extras.addItem(.separator())
        if let h = c.holidayToday, !c.wearsParty {   // am Party-Tag hat der Partyhut Vorrang
            extras.addItem(special(toggle(h.hatTitle, c.wearsHoliday) { c.toggleHoliday() }))
        }
        // Saisonales nur zur passenden Zeit – mit „Special“-Schild, damit man merkt: gibt's nicht immer
        let d = Calendar.current.dateComponents([.month, .day], from: Date())
        let advent = d.month == 12 || (d.month == 1 && (d.day ?? 0) <= 6)
        if advent || c.santaOn() {
            extras.addItem(special(toggle(tr("Santa hat", "Weihnachtsmütze"), c.santaOn() && !c.wearsParty) { c.toggleSanta() }))
        }
        if c.partyDay() {   // nur an Geburtstag und Silvester
            extras.addItem(special(toggle(tr("Party hat", "Partyhut"), c.wearsParty) { c.toggleParty() }))
        }
        let look = NSMenu()
        look.addItem(submenu(tr("Coat", "Fell"), coats))
        look.addItem(submenu(tr("Accessories", "Accessoires"), extras))
        menu.addItem(submenu(tr("Appearance", "Aussehen"), look))

        let screens = NSScreen.screens
        if screens.count > 1 {
            let sub = NSMenu()
            let all = ActionItem(tr("All – \(n) roams around", "Alle – \(n) wandert herum")) { c.chooseScreen(nil) }
            all.state = Settings.screenID == nil ? .on : .off
            sub.addItem(all)
            sub.addItem(.separator())
            for (i, s) in screens.enumerated() {
                let id = CatController.displayID(s)
                let it = ActionItem(s.localizedName.isEmpty ? tr("Display \(i + 1)", "Bildschirm \(i + 1)") : s.localizedName) { c.chooseScreen(id) }
                it.state = Settings.screenID == id ? .on : .off
                sub.addItem(it)
            }
            menu.addItem(submenu(tr("Display", "Bildschirm"), sub))
        }
        menu.addItem(toggle(tr("Sounds", "Töne"), Settings.soundEnabled) {
            Settings.soundEnabled.toggle()
            if !Settings.soundEnabled { c.sound.stopAll() }
        })
        menu.addItem(submenu(tr("Language", "Sprache"), Self.languageMenu()))
        menu.addItem(.separator())

        menu.addItem(ActionItem(c.isHidden ? tr("Bring \(n) back", "\(n) zurückholen") : tr("Hide \(n)", "\(n) verstecken")) { c.setHidden(!c.isHidden) })
        menu.addItem(ActionItem(tr("About \(n) …", "Über \(n) …")) { [weak self] in self?.showAbout() })
        menu.addItem(ActionItem(tr("Quit", "Beenden")) { NSApp.terminate(nil) })
    }

    private func toggle(_ title: String, _ on: Bool, _ action: @escaping () -> Void) -> NSMenuItem {
        let it = ActionItem(title, handler: action)
        it.state = on ? .on : .off
        return it
    }

    /// Hängt ein kleines farbiges „Special“-Schild an den Menütitel.
    private func special(_ it: NSMenuItem) -> NSMenuItem {
        let title = NSMutableAttributedString(string: it.title + "  ", attributes: [.font: NSFont.menuFont(ofSize: 0)])
        let pill = NSTextAttachment()
        pill.image = Self.pill
        pill.bounds = NSRect(x: 0, y: -2.5, width: Self.pill.size.width, height: Self.pill.size.height)
        title.append(NSAttributedString(attachment: pill))
        it.attributedTitle = title
        return it
    }

    /// Sprache: Automatisch (wie das System), English, Deutsch – jede Sprache in sich selbst benannt
    static func languageMenu() -> NSMenu {
        let m = NSMenu()
        let sys = L10n.systemLang == .de ? "Deutsch" : "English"
        let choices: [(String, L10n.Lang?)] = [(tr("Automatic (\(sys))", "Automatisch (\(sys))"), nil), ("English", .en), ("Deutsch", .de)]
        for (i, (title, lang)) in choices.enumerated() {
            let it = ActionItem(title) {
                Settings.language = lang
                NotificationCenter.default.post(name: L10n.changed, object: nil)
            }
            it.state = Settings.language == lang ? .on : .off
            m.addItem(it)
            if i == 0 { m.addItem(.separator()) }
        }
        return m
    }

    private static var pills: [L10n.Lang: NSImage] = [:]
    private static var pill: NSImage {
        if let p = pills[L10n.lang] { return p }
        let p = makePill()
        pills[L10n.lang] = p
        return p
    }

    private static func makePill() -> NSImage {
        let text = NSAttributedString(string: tr("Special", "Spezial"), attributes: [
            .font: NSFont.systemFont(ofSize: 9.5, weight: .bold), .foregroundColor: NSColor.white])
        let size = NSSize(width: ceil(text.size().width) + 12, height: 15)
        return NSImage(size: size, flipped: false) { r in
            NSColor(calibratedRed: 0.93, green: 0.45, blue: 0.20, alpha: 1).setFill()
            NSBezierPath(roundedRect: r, xRadius: r.height / 2, yRadius: r.height / 2).fill()
            text.draw(at: NSPoint(x: 6, y: (r.height - text.size().height) / 2 + 0.5))
            return true
        }
    }

    private func submenu(_ title: String, _ sub: NSMenu) -> NSMenuItem {
        let it = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        it.submenu = sub
        return it
    }

    private static var coatIcons: [CoatVariant: NSImage] = [:]
    private static func coatIcon(_ v: CoatVariant) -> NSImage {
        if let i = coatIcons[v] { return i }
        let i = NameWindow.catPortrait(coat: v, size: NSSize(width: 40, height: 32))
        coatIcons[v] = i
        return i
    }

    private func showAbout() {
        guard let c = controller else { return }
        if aboutWindow == nil { aboutWindow = AboutWindow(cat: c.cat) }
        aboutWindow?.show()
    }

    /// Kleiner Katzenkopf als Template-Icon (passt sich hell/dunkel an).
    static func catHeadIcon() -> NSImage {
        let img = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            NSColor.black.setFill()
            NSBezierPath(ovalIn: NSRect(x: 2.5, y: 2.5, width: 13, height: 10.5)).fill()
            let ears = NSBezierPath()
            ears.move(to: NSPoint(x: 2.6, y: 8)); ears.line(to: NSPoint(x: 3.6, y: 15.8)); ears.line(to: NSPoint(x: 8, y: 11.5)); ears.close()
            ears.move(to: NSPoint(x: 15.4, y: 8)); ears.line(to: NSPoint(x: 14.4, y: 15.8)); ears.line(to: NSPoint(x: 10, y: 11.5)); ears.close()
            ears.fill()
            // Augen ausstanzen
            NSGraphicsContext.current?.compositingOperation = .clear
            NSBezierPath(ovalIn: NSRect(x: 5.6, y: 6.6, width: 2, height: 2.6)).fill()
            NSBezierPath(ovalIn: NSRect(x: 10.4, y: 6.6, width: 2, height: 2.6)).fill()
            return true
        }
        img.isTemplate = true
        return img
    }
}
