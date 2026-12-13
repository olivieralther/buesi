#!/bin/bash
# Zählt, wie oft Büsi heruntergeladen wurde – aus den Server-Logs des Hosters (cyon).
#   ./stats.sh           Logs holen, Zahlen nachführen, Übersicht zeigen
#   ./stats.sh --show    nur die gespeicherte Übersicht zeigen (ohne Server)
#
# Datenschutz: Die Logs werden nur gelesen und sofort zusammengezählt. Gespeichert werden
# ausschliesslich Tageszahlen (stats/downloads.csv) – keine IP-Adressen, keine Browserangaben.
#
# cyon löscht die rohen Logs täglich. Damit nichts verloren geht, entweder
#   – im my.cyon unter Statistik → Raw Logs „Die generierten Logs auf meinem Webspace archivieren“
#     (und „Ende Monat … des Vormonats entfernen“) einschalten und mindestens monatlich zählen, oder
#   – das Skript täglich laufen lassen.
# Zugang wie bei deploy.sh über .deploy.conf (SSH-Schlüssel).
set -euo pipefail
cd "$(dirname "$0")"

CSV=stats/downloads.csv
mkdir -p stats
[ -f "$CSV" ] || echo "datum,downloads,dmg,zip,von_en,von_de,andere" > "$CSV"

if [ "${1:-}" != "--show" ]; then
  CONF=.deploy.conf
  [ -f "$CONF" ] || { echo "Fehlt: $CONF – siehe .deploy.conf.example."; exit 1; }
  # shellcheck disable=SC1090
  source "$CONF"
  : "${HOST:?HOST fehlt in $CONF}" "${SFTP_USER:?SFTP_USER fehlt in $CONF}"
  PORT="${PORT:-22}"
  KEY="${KEY:-$HOME/.ssh/id_ed25519}"
  # Name der Log-Datei bei cyon: bei Addon-Domains „addon-<name>.<hauptdomain>“ (siehe ~/access-logs/)
  LOG_NAME="${LOG_NAME:-buesi.app}"

  # Auf dem Server nur die Download-Zeilen heraussuchen (aktuelle Logs + Archiv)
  remote='cd ~ || exit 1
for f in access-logs/'"$LOG_NAME"' access-logs/'"$LOG_NAME"'-ssl_log; do [ -f "$f" ] && cat "$f"; done
for f in logs/'"$LOG_NAME"'*.gz; do [ -f "$f" ] && gzip -dc "$f"; done
true'
  lines=$(ssh -p "$PORT" -i "$KEY" -o BatchMode=yes -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new \
            "$SFTP_USER@$HOST" "$remote" | grep -E '"GET /download/[^ "]+\.(dmg|zip)' || true)

  # Zählen: nur vollständige Downloads (Status 200, mind. 1 MB), ohne Bots,
  # dieselbe Adresse + Datei am selben Tag nur einmal. Ergebnis: eine Zeile pro Tag.
  fresh=$(printf '%s\n' "$lines" | awk '
    BEGIN {
      split("Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec", m, " ")
      for (i = 1; i <= 12; i++) mon[m[i]] = sprintf("%02d", i)
    }
    NF < 10 { next }
    {
      ua = tolower($0)
      if (ua ~ /bot|crawl|spider|slurp|curl|wget|python|go-http|httpclient|headless|preview|scan/) next
      status = $9; bytes = $10
      if (status != 200 || bytes + 0 < 1000000) next
      split(substr($4, 2), d, "[/:]")
      day = d[3] "-" mon[d[2]] "-" sprintf("%02d", d[1])
      path = $7; sub(/\?.*/, "", path)
      type = (path ~ /\.zip$/) ? "zip" : "dmg"
      key = $1 SUBSEP day SUBSEP type
      if (seen[key]++) next
      ref = $11
      # Herkunft (früher Schweizerdeutsch unter /ch/, heute Deutsch unter /de/)
      from = (ref ~ /buesi\.app\/(de|ch)\//) ? "de" : (ref ~ /buesi\.app/) ? "en" : "x"
      days[day] = 1; total[day]++; t[day, type]++; f[day, from]++
    }
    END {
      for (day in days) printf "%s,%d,%d,%d,%d,%d,%d\n", day, total[day], t[day,"dmg"], t[day,"zip"], f[day,"en"], f[day,"de"], f[day,"x"]
    }')

  # Gespeicherte Tage durch frisch gezählte ersetzen (die Logs sind vollständiger als der letzte Stand)
  if [ -n "$fresh" ]; then
    new=$(mktemp); tmp=$(mktemp)
    printf '%s\n' "$fresh" > "$new"
    { head -1 "$CSV"
      { tail -n +2 "$CSV" | awk -F, 'NR == FNR { skip[$1] = 1; next } !skip[$1]' "$new" -
        cat "$new"; } | sort
    } > "$tmp"
    mv "$tmp" "$CSV"
    rm -f "$new"
  fi
  echo "→ $(printf '%s\n' "$fresh" | grep -c . || true) Tag(e) aus den Server-Logs nachgeführt."
fi

# Übersicht
awk -F, -v today="$(date +%Y-%m-%d)" -v week="$(date -v-6d +%Y-%m-%d 2>/dev/null || date -d '6 days ago' +%Y-%m-%d)" '
  NR == 1 { next }
  {
    all += $2; dmg += $3; zip += $4; en += $5; de += $6; x += $7
    if ($1 >= week) w += $2
    if ($1 == today) td += $2
    month = substr($1, 1, 7); pm[month] += $2
    if (first == "") first = $1
  }
  END {
    if (NR <= 1) { print "Noch keine Downloads gezählt."; exit }
    printf "\n🐱 Büsi-Downloads (seit %s)\n\n", first
    printf "  Heute            %6d\n", td
    printf "  Letzte 7 Tage    %6d\n", w
    printf "  Total            %6d   (DMG %d · ZIP %d)\n", all, dmg, zip
    printf "  Gekommen von     EN-Seite %d · DE-Seite %d · direkt/anderswo %d\n\n", en, de, x
    print "  Pro Monat:"
    n = 0; for (k in pm) keys[++n] = k
    for (i = 1; i <= n; i++) for (j = i + 1; j <= n; j++) if (keys[j] < keys[i]) { s = keys[i]; keys[i] = keys[j]; keys[j] = s }
    for (i = 1; i <= n; i++) printf "    %s  %6d\n", keys[i], pm[keys[i]]
  }' "$CSV"
