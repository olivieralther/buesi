import AppKit

// Entwickler-Hilfe: `Buesi --snapshot <ordner>` rendert alle Grundposen als PNG.
if CommandLine.arguments.count >= 3, CommandLine.arguments[1] == "--snapshot" {
    Snapshot.renderAll(to: CommandLine.arguments[2])
    exit(0)
}

// `Buesi --icon <symbol.png> [vorschau.png]` zeichnet App-Symbol und Link-Vorschaubild.
if CommandLine.arguments.count >= 3, CommandLine.arguments[1] == "--icon" {
    Snapshot.renderIcon(to: CommandLine.arguments[2])
    if CommandLine.arguments.count >= 4 { Snapshot.renderOG(to: CommandLine.arguments[3]) }
    exit(0)
}

// `Buesi --frames <ordner>` rendert die Bildfolge der animierten Büsi für die Website.
if CommandLine.arguments.count >= 3, CommandLine.arguments[1] == "--frames" {
    Snapshot.renderHeroFrames(to: CommandLine.arguments[2])
    exit(0)
}

// `Buesi --selftest [läufe] [minuten]` prüft im Zeitraffer die Regeln aus TESTKONZEPT.md.
if CommandLine.arguments.count >= 2, CommandLine.arguments[1] == "--selftest" {
    let a = CommandLine.arguments
    SelfTest.run(runs: a.count > 2 ? Int(a[2]) ?? 20 : 20, minutes: a.count > 3 ? Double(a[3]) ?? 60 : 60)
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
