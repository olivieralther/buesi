#!/bin/zsh
# Baut Büsi.app (ohne Xcode, nur Command Line Tools nötig).
set -euo pipefail
cd "${0:A:h}"

APP="build/Büsi.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

# Universal: läuft auf Apple Silicon und Intel-Macs
TMP=$(mktemp -d)
for arch in arm64 x86_64; do
  swiftc -O -target $arch-apple-macos11 -module-name Buesi \
    Sources/Buesi/*.swift -o "$TMP/Buesi-$arch"
done
lipo -create "$TMP/Buesi-arm64" "$TMP/Buesi-x86_64" -output "$APP/Contents/MacOS/Buesi"
rm -rf "$TMP"

cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/Sounds/*.wav "$APP/Contents/Resources/"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
cp -R Resources/*.lproj "$APP/Contents/Resources/"
codesign --force --sign - "$APP" >/dev/null 2>&1 || true

echo "✅ $APP gebaut. Starten mit: open \"$APP\""
