# Büsi veröffentlichen (ohne App Store, ohne Developer-Konto)

## Neue Version bauen

1. Version in `Resources/Info.plist` erhöhen (`CFBundleShortVersionString`, `CFBundleVersion`).
2. Selbsttest laufen lassen:
   `./build.sh && CFFIXED_USER_HOME=/tmp/buesi-test build/Büsi.app/Contents/MacOS/Buesi --selftest 300 90`
3. `./release.sh` baut die Universal-App (Apple Silicon + Intel) und erzeugt:
   - `dist/Buesi-<version>.dmg` und `.zip`
   - `dist/SHA256SUMS-<version>.txt`
   - eine Kopie davon in `site/download/` (plus `Buesi.dmg` als fester Link für die Seite)
4. In `site/index.html` Versionsnummer, Grösse und den Namen der Prüfsummen-Datei anpassen.

## Landing Page auf buesi.app

Der Ordner `site/` ist die fertige Seite (statisch, keine Cookies, nichts von fremden Servern).

1. **HTTPS aktivieren** (beim Hoster, z. B. Let's Encrypt) – `.app`-Domains laden ohne HTTPS gar nicht.
2. **Platzhalter ausfüllen** in `site/impressum.html` und `site/datenschutz.html` (alles in `[eckigen Klammern]`).
3. **Hochladen:** den *Inhalt* von `site/` ins Hauptverzeichnis der Domain – inklusive
   `download/` und der versteckten Datei `.htaccess` (FTP-Programme blenden Dateien mit Punkt oft aus).
4. **Prüfen:**
   - `https://buesi.app` lädt, `http://` und `www.` leiten weiter
   - Download-Knopf lädt `Buesi.dmg` als Datei (nicht als Text im Browser)
   - `https://buesi.app/gibtsnicht` zeigt die Karton-Seite
   - Link in Messages/WhatsApp zeigt das Vorschaubild (`img/og.png`)

`.htaccess` gilt für Apache (die meisten Webhoster). Bei nginx die Regeln dort sinngemäss beim Hoster eintragen.

## Warum fragt macOS beim ersten Start?

Ohne kostenpflichtiges Apple-Developer-Konto (99 USD/Jahr) kann die App nicht notarisiert werden. Sie ist nur
ad-hoc signiert. macOS blockiert sie deshalb beim ersten Start; Nutzer erlauben sie einmal unter
*Systemeinstellungen → Datenschutz & Sicherheit → Dennoch öffnen*. Die Seite erklärt das Schritt für Schritt.

Wird Büsi später notarisiert, fällt diese Hürde weg – am Code muss dafür nichts geändert werden.

## Vor dem Veröffentlichen prüfen

- [ ] Die DMG auf einem anderen Mac (oder anderem Benutzer) laden, installieren, erster Start mit „Dennoch öffnen“
- [ ] Adoption: Name und Fell wählen
- [ ] Checkliste von Hand aus `TESTKONZEPT.md`, Abschnitt 5
- [ ] Lizenz festlegen, falls der Quellcode öffentlich wird

## Hochladen (SFTP)

Einmalig: `.deploy.conf.example` nach `.deploy.conf` kopieren und ausfüllen
(Server, Benutzer, Webroot), öffentlichen SSH-Schlüssel beim Hoster hinterlegen.

```bash
./release.sh            # App bauen, DMG/ZIP nach site/download
./deploy.sh --dry-run   # zeigen, was hochgeladen würde
./deploy.sh             # hochladen und Erreichbarkeit prüfen
```
