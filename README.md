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

- **Ein Menü** – in der Menüleiste und per Rechtsklick auf Büsi genau gleich: füttern, spielen, schlafen legen/aufwecken · Aussehen (Fell, Accessoires) · Bildschirm (bei mehreren) · Töne (anfangs aus) · Sprache (automatisch, English, Deutsch) · verstecken · Über Büsi – bewusst ohne Tastenkürzel
- **Auf Büsi:** anklicken = streicheln, ziehen = hochheben, Rechtsklick = kleines Menü
- **Spielen** bringt jedes Mal etwas anderes (nie dasselbe wie die letzten paar Male): Wollknäuel, Spielzeugmaus, Glöckchenball, Papierkugel, Stofffisch, Sprungfeder, Feder (schwebt), Weinkorken, Haargummi, Kronkorken mit Schweizerkreuz, Katzenminze-Kissen, Pingpongball, Plüsch-Erdbeere, Pompon, Stoffwürfel, Kastanie, Laserpunkt, Federangel oder ein Schmetterling – manchmal zwei Sachen auf einmal
- **Fell:** Ragdoll, orange oder braun getigert, Britisch Kurzhaar, schwarz, weiss, schwarz-weiss, Glückskatze, Siam – bei der Adoption wählen, später im Menü „Fell“ wechseln
- **Halsband** (Aussehen → Accessoires → Halsband): keins (Start), Schweizer Halsband, Glöckchen (klingelt leise beim Laufen und Landen, wenn Töne an sind), Schleife oder Namensschild mit ihrem Anfangsbuchstaben. Zu Weihnachten trägt sie stattdessen den Schal
- **Feiertage** – Büsi zieht sich von selbst etwas an; nur an diesen Tagen im Menü, mit orangem „Spezial“-Schild, abnehmen gilt fürs laufende Jahr:
  Fasnacht (Schmudo bis Basler Mittwoch): Augenmaske, ab und zu Konfetti · Valentinstag: rosa Schleife, doppelt so viele Herzli ·
  Ostern (Karfreitag bis Ostermontag): Hasenohren, Geschenke sind meist bemalte Eier · 31. Juli/1. August: Schweizer Fähnchen ·
  Halloween (24.–31. Oktober): Hexenhut · Advent bis Stephanstag: Weihnachtsmütze mit Schal · Geburtstag und Silvester: Partyhut
- **Füttern** stellt einen Napf hin; leer gefressen verschwindet er wieder
- Name und Fell (acht Varianten) wählt man einmal bei der Adoption, der Charakter wird ausgewürfelt und nie angezeigt

## Was einfach passiert

- Sitzen, putzen, dösen, einrollen und schlafen, gähnen, strecken, miauen, schnurren – je nach Tageszeit und Charakter
- Springt auf Fensteroberkanten, fährt mit, wenn das Fenster verschoben wird, und fällt sanft, wenn es verschwindet
  (nur Position und Grösse der Fenster werden gelesen, keine Inhalte, keine Berechtigungen)
- Setzt sich ab und zu frech genau auf das Fenster, in dem du gerade arbeitest
- Läuft unten am Bildschirmrand; das Dock ist eine Stufe: sie hüpft seitlich hinauf, läuft darüber, schläft gern dort und springt am Ende wieder hinunter – nie dahinter (Breite aus der Anzahl Symbole geschätzt)
- Springt auch auf Desktop-Widgets: taucht dahinter ab und guckt über die Kante hervor (Widgets liegen vor ihr, aber hinter allen Fenstern)
- Springt auf niedrige Fenster, klettert an der Seitenkante hoher Fenster hoch, gumpt ab und zu von Fenster zu Fenster
- Spielt Verstecken hinter Fenstern: verschwindet, guckt ein paar Mal hervor (mal kurz, mal lange, mal an der anderen Kante), duckt sich weg, wenn die Maus kommt; schnuppert am Mauszeiger, Zoomies, Schwanz jagen
- Jagt, was gerade herumfliegt: im Frühling und Sommer Schmetterlinge, im Herbst ein trudelndes Blatt, im Winter Schneeflocken (dann rieseln ein paar mit)
- Wandert über alle Bildschirme; schläft manchmal auf dem Dock, im Karton oder oben auf dem Katzenbaum
- Ab und zu steht etwas Neues da – ein Karton, eine Papiertüte, ein Kissen oder ein Katzenbaum (zum Hochspringen und Kratzen); tagsüber manchmal ein Sonnenfleck, der langsam weiterwandert (sie rutscht hinterher); vor Halloween ein Kürbis, im Advent ein Tannenbäumchen mit Päckchen. Sie kann nicht widerstehen. Irgendwann ist es wieder weg; per Rechtsklick → „Wegräumen“ räumst du es (wie jeden Gegenstand) weg. Nie liegt sie halb davor: entweder drin oder daneben
- Bringt manchmal ein kleines Geschenk (Spielzeugmaus, Blume, Blatt, an Ostern ein bemaltes Ei)
- Sammelt gemeinsame Erinnerungen (erster Tag, erste Woche, erstes Schnurren, erstes Geschenk, Lieblingsspielzeug, erster Geburtstag)
- Innen nur drei Zustände: müde, hungrig, anhänglich. Nichts fällt ins Bodenlose, kein Druck, keine Punkte

Büsi lebt auf dem Schreibtisch: über den Symbolen, hinter den Fenstern. Pausiert bei Sperre und Ruhezustand
und zeichnet nur so oft wie nötig (5–60 Bilder pro Sekunde je nach Aktivität; 60 nur kurz bei Haltungswechseln).

## Sprachen

Englisch und Deutsch – automatisch wie das System (Deutsch auch bei Schweizerdeutsch), im Menü unter „Sprache“ fest einstellbar.
Pro App umstellbar unter *Systemeinstellungen → Allgemein → Sprache & Region → Apps*.
Texte stehen direkt im Code als `tr("English", "Deutsch")` (`L10n.swift`); intern gespeicherte Namen
(Spielzeug-Statistik, Erinnerungen) bleiben hochdeutsch, damit alte Spielstände passen.
Zum Testen: `BUESI_LANG=en` bzw. `BUESI_LANG=de`. Landing Page: `site/index.html` (EN) und `site/de/` (DE).

## Downloads zählen

`./stats.sh` liest per SSH die Server-Logs von buesi.app (Zugang wie `deploy.sh` über `.deploy.conf`),
zählt vollständige Downloads ohne Bots und Doppelklicks und führt Tageszahlen in `stats/downloads.csv`
(keine IP-Adressen). `./stats.sh --show` zeigt nur die Übersicht. cyon löscht die rohen Logs täglich –
im my.cyon „Logs archivieren“ einschalten oder das Skript täglich laufen lassen.

## Aufbau

| Datei | Rolle |
|---|---|
| `Cat.swift` | Innerer Zustand, Charakter, Speichern |
| `BehaviorEngine.swift` | Aktivitäten & Entscheidungen |
| `BehaviorEngine+Climb.swift` | Springen, an Fensterkanten hochklettern, von Fenster zu Fenster, herunterkommen |
| `BehaviorEngine+Dock.swift` | Das Dock als Stufe |
| `BehaviorEngine+Peek.swift` | Versteckspiel hinter Fenstern |
| `BehaviorEngine+Play.swift` | Spielzeug, Laser/Federangel, Schmetterling, Erschrecken |
| `BehaviorEngine+Widget.swift` | Hinter Desktop-Widgets abtauchen und hervorgucken |
| `BehaviorEngine+Rub.swift` | Köpfeln am Mauszeiger |
| `BehaviorEngine+Specials.swift` | Besondere Ereignisse, Bildschirmwechsel |
| `Pose.swift` | Pose-Parameter, weiche Übergänge |
| `CatRenderer.swift` | Prozedurale Zeichnung der Katze (Core Graphics) |
| `Coat.swift` | Fellvarianten & Mützen |
| `CatController.swift` | Animationsschleife, Effekte, Spielen, Überraschungs-Möbel |
| `DesktopWindow.swift` | Fenster & Maus |
| `Items.swift` | Napf, Spielzeug, Möbel (Karton, Tüte, Kissen, Katzenbaum), Geschenk |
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
Ereignis aus und protokolliert Aktivitätswechsel. Möbel: `newbox`, `newbag`, `newcushion`, `newtree`; dazu `box`, `tree`, `scratch`.
Mit NSUnbufferedIO=YES ist das Protokoll auch in eine Datei sofort lesbar.

## Veröffentlichen

`./release.sh` baut die Universal-App und verpackt sie als DMG/ZIP; die Landing Page liegt in `site/`. Details in `RELEASE.md`.

## Lizenz

MIT (siehe `LICENSE`). Katzentöne: BigSoundBank.com, CC0.
