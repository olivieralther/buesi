# Büsi 🐱

Eine kleine Katze, die auf dem Mac-Desktop lebt. Privates Hobbyprojekt.

**Leitsatz:** Wenig, was man bedient – viel, was einfach passiert. Simpel, aber nie langweilig.

## Bauen & Starten

Nur die Command Line Tools sind nötig (kein Xcode):

```bash
./build.sh
open "build/Büsi.app"
```

Büsi erscheint ohne Dock-Icon; der Katzenkopf in der Menüleiste ist alles, was es an Bedienung gibt.

## Was man tun kann

- **Ein Menü** – in der Menüleiste und per Rechtsklick auf Büsi genau gleich: füttern, spielen, schlafen legen/aufwecken · Aussehen (Fell, Accessoires) · Bildschirm (bei mehreren) · Töne (anfangs aus) · verstecken · Über Büsi – bewusst ohne Tastenkürzel
- **Auf Büsi:** anklicken = streicheln, ziehen = hochheben, Rechtsklick = kleines Menü
- **Spielen** bringt jedes Mal etwas anderes (nie dasselbe wie die letzten paar Male): Wollknäuel, Spielzeugmaus, Glöckchenball, Papierkugel, Stofffisch, Sprungfeder, Feder (schwebt), Weinkorken, Haargummi, Kronkorken mit Schweizerkreuz, Katzenminze-Kissen, Pingpongball, Plüsch-Erdbeere, Pompon, Stoffwürfel, Kastanie, Laserpunkt, Federangel oder ein Schmetterling – manchmal zwei Sachen auf einmal
- **Fell:** Ragdoll, orange oder braun getigert, Britisch Kurzhaar, schwarz, weiss, schwarz-weiss, Glückskatze, Siam – bei der Adoption wählen, später im Menü „Fell“ wechseln
- **Accessoires** (Aussehen → Accessoires): Halsband – feines rotes Band mit kleiner Schweizerfahne unter dem Kinn (anfangs aus; zu Weihnachten stattdessen der Schal)
- **Mützen:** Die Weihnachtsmütze (mit Schal) setzt Büsi in der Weihnachtszeit von selbst auf; ein- oder ausschalten gilt fürs laufende Jahr. Am Geburtstag und an Silvester gibt’s den Partyhut – nur an diesen Tagen im Menü
- **Füttern** stellt einen Napf hin; leer gefressen verschwindet er wieder
- Name und Fell (acht Varianten) wählt man einmal bei der Adoption, der Charakter wird ausgewürfelt und nie angezeigt

## Was einfach passiert

- Sitzen, putzen, dösen, einrollen und schlafen, gähnen, strecken, miauen, schnurren – je nach Tageszeit und Charakter
- Springt auf Fensteroberkanten, fährt mit, wenn das Fenster verschoben wird, und fällt sanft, wenn es verschwindet
  (nur Position und Grösse der Fenster werden gelesen, keine Inhalte, keine Berechtigungen)
- Setzt sich ab und zu frech genau auf das Fenster, in dem du gerade arbeitest
- Läuft unten am Bildschirmrand; das Dock ist eine Stufe: sie hüpft seitlich hinauf, läuft darüber, schläft gern dort und springt am Ende wieder hinunter – nie dahinter (Breite aus der Anzahl Symbole geschätzt)
- Springt auf niedrige Fenster, klettert an der Seitenkante hoher Fenster hoch, gumpt ab und zu von Fenster zu Fenster
- Spielt Verstecken hinter Fenstern: verschwindet, guckt ein paar Mal hervor (mal kurz, mal lange, mal an der anderen Kante), duckt sich weg, wenn die Maus kommt; schnuppert am Mauszeiger, Zoomies, Schwanz jagen, Schmetterlinge
- Wandert über alle Bildschirme; schläft manchmal auf dem Dock oder im Karton
- Ab und zu steht ein Karton da – sie kann nicht widerstehen. Irgendwann ist er wieder weg
- Bringt manchmal ein kleines Geschenk; Weihnachtsmütze im Advent, Partyhut an Neujahr und am Adoptionstag
- Sammelt gemeinsame Erinnerungen (erster Tag, erste Woche, erstes Schnurren, erstes Geschenk, Lieblingsspielzeug, erster Geburtstag)
- Innen nur drei Zustände: müde, hungrig, anhänglich. Nichts fällt ins Bodenlose, kein Druck, keine Punkte

Büsi lebt auf dem Schreibtisch: über den Symbolen, hinter den Fenstern. Pausiert bei Sperre und Ruhezustand
und zeichnet nur so oft wie nötig (6–30 Bilder pro Sekunde je nach Aktivität).

## Aufbau

| Datei | Rolle |
|---|---|
| `Cat.swift` | Innerer Zustand, Charakter, Speichern |
| `BehaviorEngine.swift` | Aktivitäten & Entscheidungen |
| `BehaviorEngine+Climb.swift` | Springen, an Fensterkanten hochklettern, von Fenster zu Fenster, herunterkommen |
| `BehaviorEngine+Dock.swift` | Das Dock als Stufe |
| `BehaviorEngine+Peek.swift` | Versteckspiel hinter Fenstern |
| `BehaviorEngine+Play.swift` | Spielzeug, Laser/Federangel, Schmetterling, Erschrecken |
| `BehaviorEngine+Rub.swift` | Köpfeln am Mauszeiger |
| `BehaviorEngine+Specials.swift` | Besondere Ereignisse, Bildschirmwechsel |
| `Pose.swift` | Pose-Parameter, weiche Übergänge |
| `CatRenderer.swift` | Prozedurale Zeichnung der Katze (Core Graphics) |
| `Coat.swift` | Fellvarianten & Mützen |
| `CatController.swift` | Animationsschleife, Effekte, Spielen, Karton |
| `DesktopWindow.swift` | Fenster & Maus |
| `Items.swift` | Napf, Spielzeug, Karton, Geschenk |
| `World.swift` | Fensterkanten, Verstecke, Bildschirme, Laserpunkt |
| `Memories.swift` | Erinnerungen, Jahreszeiten, besondere Tage |
| `SoundEngine.swift` | Miauen, Fiepen, Schnurren |
| `SystemEventManager.swift` | Sperre, Ruhezustand, Monitorwechsel |
| `Persistence.swift` | JSON unter `~/Library/Application Support/Büsi/buesi.json` |
| `NameWindow.swift` | Adoption |
| `AboutWindow.swift` | „Über Büsi“ |
| `AppDelegate.swift` | Menüleiste |
| `SelfTest.swift` | Zeitraffer-Selbsttest (siehe `TESTKONZEPT.md`) |

## Klänge

Echte Katzenaufnahmen von [BigSoundBank.com](https://bigsoundbank.com) – Joseph Sardin, CC0 (gemeinfrei):
„Little meow of a cat“ #1, #2, #3, #5, „Mewing kitten 3 weeks“ und „Cat purring #3“.
Zugeschnitten, im Pegel angeglichen und das Schnurren zu einer nahtlosen Schleife geblendet (`Resources/Sounds`).
Bewusst nur Miauen, Kätzchen-Fiepen und Schnurren – alles andere bleibt leise.

Entwickler-Hilfen: `…/Buesi --snapshot <ordner>` rendert die Posen als PNG.
`CFFIXED_USER_HOME=<testordner> …/Buesi --selftest [läufe] [minuten]` prüft im Zeitraffer die Regeln aus `TESTKONZEPT.md`.
`BUESI_LOG=1 BUESI_DEBUG_SEQ="feed,play,newbox,visit,peek" …/Buesi` löst alle 12 Sekunden das nächste
Ereignis aus und protokolliert Aktivitätswechsel.

## Veröffentlichen

`./release.sh` baut die Universal-App und verpackt sie als DMG/ZIP; die Landing Page liegt in `site/`. Details in `RELEASE.md`.

## Lizenz

MIT (siehe `LICENSE`). Katzentöne: BigSoundBank.com, CC0.
