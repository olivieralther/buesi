#!/bin/bash
# Lädt site/ per SFTP auf den Webserver (buesi.app).
#   ./deploy.sh            hochladen
#   ./deploy.sh --dry-run  nur zeigen, was passieren würde
# Zugangsdaten stehen in .deploy.conf (nicht im Git), Anmeldung per SSH-Schlüssel.
set -euo pipefail
cd "$(dirname "$0")"

CONF=.deploy.conf
[ -f "$CONF" ] || { echo "Fehlt: $CONF – kopiere .deploy.conf.example und fülle es aus."; exit 1; }
# shellcheck disable=SC1090
source "$CONF"
: "${HOST:?HOST fehlt in $CONF}" "${SFTP_USER:?SFTP_USER fehlt in $CONF}" "${REMOTE_DIR:?REMOTE_DIR fehlt in $CONF}"
PORT="${PORT:-22}"
KEY="${KEY:-$HOME/.ssh/id_ed25519}"
SITE_URL="${SITE_URL:-https://buesi.app}"
DRY=0; [ "${1:-}" = "--dry-run" ] && DRY=1

SSH_OPTS=(-p "$PORT" -i "$KEY" -o BatchMode=yes -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new)
TARGET="$SFTP_USER@$HOST"

[ -f site/download/Buesi.dmg ] || { echo "Keine Downloads in site/download – zuerst ./release.sh ausführen."; exit 1; }
find site -name .DS_Store -delete

if ssh "${SSH_OPTS[@]}" "$TARGET" "command -v rsync" >/dev/null 2>&1; then
  echo "→ Übertragung mit rsync (nur Geändertes)"
  # --delete: auf dem Server entfernen, was in site/ nicht mehr existiert (z. B. alte Versionen).
  # cgi-bin/ legt der Hoster selbst an und bleibt.
  flags=(-rltvz --delete --exclude cgi-bin/ --exclude .DS_Store -e "ssh ${SSH_OPTS[*]}")
  if [ "$DRY" = 1 ]; then flags+=(-n); fi
  rsync "${flags[@]}" site/ "$TARGET:$REMOTE_DIR/"
else
  echo "→ Übertragung mit sftp (Server hat kein rsync, alles wird hochgeladen)"
  batch=$(mktemp)
  trap 'rm -f "$batch"' EXIT
  ( cd site
    find . -mindepth 1 -type d | sed 's|^\./||' | sort | while read -r d; do echo "-mkdir \"$REMOTE_DIR/$d\""; done
    find . -type f ! -name .DS_Store | sed 's|^\./||' | sort | while read -r f; do echo "put \"$f\" \"$REMOTE_DIR/$f\""; done
  ) > "$batch"
  if [ "$DRY" = 1 ]; then
    cat "$batch"
  else
    (cd site && sftp -b "$batch" -P "$PORT" -i "$KEY" -o BatchMode=yes -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new "$TARGET")
  fi
fi

[ "$DRY" = 1 ] && { echo "(Probelauf – nichts hochgeladen)"; exit 0; }

echo "→ Prüfe $SITE_URL"
ok=1
for p in / /de/ /style.css /download/Buesi.dmg /img/og.png /impressum.html; do
  code=$(curl -s -o /dev/null -w '%{http_code}' -I "$SITE_URL$p" || echo 000)
  printf '  %-22s %s\n' "$p" "$code"
  [ "$code" = 200 ] || ok=0
done
[ "$ok" = 1 ] && echo "✅ Online." || { echo "⚠️  Nicht alles erreichbar (HTTPS aktiv? Zielordner richtig?)"; exit 1; }
