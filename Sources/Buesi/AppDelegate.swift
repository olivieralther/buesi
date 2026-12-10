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
            menu.addItem(ActionItem("Adoption fortsetzen …") { [weak self] in self?.nameWindow?.show() })
            menu.addItem(.separator())
            menu.addItem(ActionItem("Beenden") { NSApp.terminate(nil) })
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

        menu.addItem(ActionItem("Füttern") { c.feed() })
        menu.addItem(ActionItem("Spielen") { c.play() })
        if c.isAsleep {
            menu.addItem(ActionItem("Aufwecken") { c.wake() })
        } else {
            menu.addItem(ActionItem("Schlafen legen") { c.sendToSleep() })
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
        extras.addItem(toggle("Halsband", Settings.collar) { c.toggleCollar() })
        extras.addItem(toggle("Weihnachtsmütze", c.santaOn() && !c.wearsParty) { c.toggleSanta() })
        if c.partyDay() {   // nur an Geburtstag und Silvester
            extras.addItem(toggle("Partyhut", c.wearsParty) { c.toggleParty() })
        }
        let look = NSMenu()
        look.addItem(submenu("Fell", coats))
        look.addItem(submenu("Accessoires", extras))
        menu.addItem(submenu("Aussehen", look))

        let screens = NSScreen.screens
        if screens.count > 1 {
            let sub = NSMenu()
            let all = ActionItem("Alle – \(n) wandert herum") { c.chooseScreen(nil) }
            all.state = Settings.screenID == nil ? .on : .off
            sub.addItem(all)
            sub.addItem(.separator())
            for (i, s) in screens.enumerated() {
                let id = CatController.displayID(s)
                let it = ActionItem(s.localizedName.isEmpty ? "Bildschirm \(i + 1)" : s.localizedName) { c.chooseScreen(id) }
                it.state = Settings.screenID == id ? .on : .off
                sub.addItem(it)
            }
            menu.addItem(submenu("Bildschirm", sub))
        }
        menu.addItem(toggle("Töne", Settings.soundEnabled) {
            Settings.soundEnabled.toggle()
            if !Settings.soundEnabled { c.sound.stopAll() }
        })
        menu.addItem(.separator())

        menu.addItem(ActionItem(c.isHidden ? "\(n) zurückholen" : "\(n) verstecken") { c.setHidden(!c.isHidden) })
        menu.addItem(ActionItem("Über \(n) …") { [weak self] in self?.showAbout() })
        menu.addItem(ActionItem("Beenden") { NSApp.terminate(nil) })
    }

    private func toggle(_ title: String, _ on: Bool, _ action: @escaping () -> Void) -> NSMenuItem {
        let it = ActionItem(title, handler: action)
        it.state = on ? .on : .off
        return it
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
