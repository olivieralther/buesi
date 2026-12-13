# Testkonzept Büsi

Ziel: Bugs finden, bevor Büsi sie dir zeigt. Büsi ist bewusst unberechenbar, deshalb testen wir nicht einzelne Abläufe Schritt für Schritt, sondern **Regeln, die nie verletzt werden dürfen** – über sehr viele zufällige Abläufe hinweg.

## 1. Testebenen

| Ebene | Wie | Was es findet |
|---|---|---|
| **A – Simulation** | `Buesi --selftest [läufe] [minuten]` spielt im Zeitraffer viele Stunden Katzenleben mit zufälligen Fenstern, Bildschirmen und Nutzeraktionen durch und prüft dabei laufend die Invarianten (Abschnitt 3). | Hänger, Endlosschleifen, Katze am falschen Ort, Zustandsfehler, NaN |
| **B – Echte App** | `BUESI_DEBUG_SEQ="…"` löst in der echten App gezielt Ereignisse aus, `BUESI_LOG=1` protokolliert Zustand, Position und Bildrate. Mit Testfenstern (niedrig, sehr hoch, verschoben, geschlossen). | Fehler im Zusammenspiel mit macOS: Fensterliste, Dock, Bildschirme, Fenster-Ebenen |
| **C – Darstellung** | `Buesi --snapshot <ordner>` rendert alle Posen, Felle, Spielzeuge, Halsband, Über-Fenster als PNG; Sichtprüfung. | Zeichenfehler, abgeschnittene Teile, falsche Farben |
| **D – Ressourcen** | CPU und Speicher der laufenden App beim Schlafen, Laufen und Spielen messen. | zu hohe Bildrate, Speicherlecks |
| **E – Von Hand** | Kurze Checkliste (Abschnitt 5) für das, was sich nicht automatisieren lässt (Ziehen mit der Maus, Menü-Klicks, Sperren/Entsperren). | Bedienung, Gefühl |

Alle automatischen Tests laufen mit `CFFIXED_USER_HOME=<scratch>` – sie berühren nie deinen echten Spielstand.

## 2. Szenarien

### Grundleben
- S1 Hereinspazieren beim Start, danach freies Leben über Stunden (Tag/Nacht, alle Jahreszeiten)
- S2 Bedürfnisse: Energie und Sättigung bleiben in 0…100, sie fällt nie unter die Wohlfühlgrenze
- S3 Schlafen → Aufwachen (Zeit, Rufen, Futterduft, Menü „Aufwecken“, Mac entsperrt)

### Nutzeraktionen (Menü und Maus)
- S4 Füttern: Napf erscheint neben ihr (nie hinter dem Dock), sie geht hin, frisst, Napf leert sich
- S5 Füttern, während sie oben auf einem Fenster oder auf dem Dock ist
- S6 Spielen: alle neun Spielzeuge, zweimal schnell hintereinander, während sie schläft, während sie oben ist
- S7 Laserpunkt/Federangel: Zeiger hoch, tief, ausserhalb, stillhalten (geht von selbst aus)
- S8 Zu mir rufen: Maus auf demselben Bildschirm, auf dem anderen, oben auf einem Fenster, während sie schläft/springt/klettert
- S9 Streicheln (Klick), Hochheben und Fallenlassen: auf den Boden, auf ein Fenster, hinter das Dock, auf den anderen Bildschirm, aus grosser Höhe
- S10 Schlafen legen, Aufwecken, Verstecken/Zurückholen, Halsband/Weihnachtsmütze/Partyhut an/aus, Fell wechseln, Töne aus/an
- S11 Bildschirm wählen: einer / alle; Wechsel mitten im Sprung, auf dem Dock, beim Hochklettern

### Umgebung
- S12 Fenster als Plattform: niedrig (Sprung), hoch (Klettern an der Kante), zu schmal, verdeckt
- S13 Fenster verschieben, während sie draufsitzt (mitfahren) – und schliessen (runterfallen)
- S14 Fenster verschieben oder schliessen, während sie an der Kante hochklettert bzw. sich dahinter versteckt
- S15 Dock: hinauf, darüber laufen, hinunter, darauf schlafen; Ziel auf der anderen Seite des Docks; nie dahinter stehen
- S16 Zwei Bildschirme: Wandern, Rufen über den Bildschirm hinweg; Bildschirm abstecken
- S17 Karton taucht auf / verschwindet, während sie drin sitzt
- S18 Versteckspiel hinter einem Fenster, Maus kommt nah, Fenster verschwindet

### Sonderfälle
- S19 Jahrestag (Geschenk), Weihnachten (Mütze, Schal), erster Start (Adoption)
- S20 Mac schläft / sperrt mitten in einer Aktion, App beenden und neu starten (Spielstand)

## 3. Invarianten (gelten immer)

| ID | Regel |
|---|---|
| I1 | Position und Pose sind immer endliche Zahlen (kein NaN/∞). |
| I2 | Energie, Sättigung, Zuneigung bleiben in 0…100; Sättigung nie unter 15. |
| I3 | Sie ist nie länger als 15 s unsichtbar ausserhalb ihres Bildschirms (ausser beim Verstecken am Rand). |
| I4 | Sie steht nie länger als 0.5 s am Boden hinter dem Dock. |
| I5 | Keine Aktivität dauert länger als ihr Maximum (z. B. Sprung 3 s, Sturz 8 s, Klettern 40 s, Laufen 120 s). |
| I6 | Beim Laufen kommt sie voran: nie 4 s ohne Bewegung. |
| I7 | Kein Flattern: nicht mehr als 25 Aktivitätswechsel in 5 s. |
| I8 | Sie schwebt nie: Ohne Fläche unter sich und ausserhalb von Sprung/Sturz/Klettern/Tragen steht sie auf dem Boden. |
| I9 | Steht sie auf einer Fläche, existiert diese Fläche (spätestens 0.5 s nach dem Verschwinden fällt sie). |
| I10 | Nach „Zu mir rufen“ ist sie (wenn sie nicht ignoriert oder weiterschläft) innerhalb von 60 s beim Mauszeiger. |
| I11 | Nach „Füttern“ frisst sie (wenn hungrig und wach) innerhalb von 60 s. |
| I12 | Hinter einer Kante steckt sie nur auf einem Widget und nur beim Versteckspiel. |
| I13 | Sie sitzt nur in Karton/Tüte/Kissen, wenn der Gegenstand da ist und sie darüber steht; sie kratzt nur, wenn ein Katzenbaum dasteht. |
| I14 | Sie liegt (schläft, döst, faulenzt, tretelt) nie halb vor Karton, Tüte, Kissen oder Katzenbaum – entweder darin bzw. darauf oder daneben. |

## 4. Ablauf

1. Simulation mit vielen Läufen; jede Regelverletzung wird mit den letzten Zuständen protokolliert.
2. Ursache finden, beheben, Simulation wiederholen bis 0 Verletzungen.
3. Szenarien der Ebene B in der echten App mit Testfenstern.
4. Snapshots und Ressourcenmessung.
5. Ergebnisse unten im Testprotokoll festhalten.

## 5. Checkliste von Hand

- [ ] Büsi mit der Maus hochheben, über das Dock ziehen und loslassen → sie hüpft aufs Dock
- [ ] Rechtsklick auf Büsi → dasselbe Menü wie in der Menüleiste
- [ ] Fell wechseln im Menü → sie schüttelt sich, neues Fell
- [ ] Mac sperren und entsperren → sie begrüsst dich manchmal
- [ ] Einen Monitor abstecken, während sie dort ist → sie taucht auf dem anderen auf

## 6. Testprotokoll

### Durchlauf 10.12.2026

**Ebene A – Simulation** (`--selftest`, drei Aufbauten: grosser Monitor + Laptop mit Dock als Stufe · nur Laptop, Dock füllt die Breite · Dock links fast am Rand)
- Insgesamt rund 4000 simulierte Katzenstunden, zuletzt 600 Läufe × 90 min und 300 Läufe × 90 min mit verschärfter Dock-Regel: **0 Regelverletzungen**
- Je Lauf zufällig: bis 7 Fenster (öffnen, verschieben, nach vorne holen, schliessen), Füttern, 9 Spielzeuge, Laser, Rufen, Streicheln, Hochheben/Fallenlassen, Schlafen legen, Aufwecken, Karton, Bildschirmwahl, Verstecken, wechselnde Bildrate

**Ebene B – echte App** (Testfenster per Skript)
| Szenario | Ergebnis |
|---|---|
| R1 niedriges Fenster: hinauf, Fenster verschoben (fährt mit), Fenster zu (fällt aufs Dock) | ✅ |
| R2 hohes Fenster (900 pt) neben dem Dock: hinüber, an der Kante hochklettern, Fenster zu (fällt) | ✅ nach Fix 5 |
| R3 Fenster schliesst während des Kletterns | ✅ fällt herunter |
| R4 Versteckspiel auf dem zweiten Bildschirm, Kantenwechsel | ✅ |
| R5 auf dem Dock, hungrig, Füttern → wacht auf, springt hinunter, frisst | ✅ |
| R7 nur Laptop-Bildschirm (Dock füllt die Breite): Füttern, Spielen, Rufen | ✅ nach Fix 6 |

**Ebene C/D** – alle Posen und Felle gerendert ✅ · CPU schlafend ≈ 2 %, Speicher ≈ 50 MB ✅

**Gefundene und behobene Fehler**
1. Landet sie im Sturz auf einem Fenster, wurde sie ein Bild lang auf den Boden gezeichnet (Flackern).
2. Nach dem Absetzen hinter dem Dock lief sie manchmal hinter dem Dock entlang statt hinaufzuhüpfen.
3. Unterbrochen beim Hereinspazieren (z. B. „Schlafen legen“), blieb sie unsichtbar ausserhalb des Bildschirms.
4. Laser unter dem Dock: ständiges Hin und Her zwischen Jagen und Hinunterklettern; Laserjagd führte hinter das Dock.
5. Hohes Fenster direkt neben dem Dock: Sie wollte hinter dem Dock hochklettern und gab dann auf.
6. Laptop mit breitem Dock: Kein Boden neben dem Dock → endloses Hinunter- und Hinaufspringen. Jetzt läuft sie oben auf dem Dock, wenn daneben zu wenig Platz ist; Landeseite wird nach Platz gewählt.
7. Fenster samt Büsi auf den anderen Bildschirm gezogen → sie war dort unsichtbar. Jetzt zieht sie mit (oder springt ab, wenn ein fester Bildschirm gewählt ist).
8. Dock ändert sich (App startet/endet) → sie wurde ohne Animation vom Dock auf den Boden versetzt. Jetzt bleibt sie sitzen bzw. fällt sichtbar.
9. Körbchen konnte hinter dem Dock stehen → Körbchen später ganz entfernt (Wunsch).
10. Abbruch über das Dock vergass einen „danach“-Schritt (im Code-Review gefunden).

**Offen / nur von Hand prüfbar**: Checkliste Abschnitt 5.
