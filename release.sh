#!/bin/zsh
# Baut Büsi und verpackt es für die Landing Page: dist/Buesi-<version>.dmg (+ .zip) und SHA-256-Prüfsummen.
# Ohne Apple-Developer-Konto: die App ist nur ad-hoc signiert (siehe site/ → „Erster Start“).
set -euo pipefail
cd "${0:A:h}"

./build.sh
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" Resources/Info.plist)
APP="build/Büsi.app"
mkdir -p dist
DMG="dist/Buesi-$VERSION.dmg"
ZIP="dist/Buesi-$VERSION.zip"
rm -f "$DMG" "$ZIP"

# DMG: App + Verknüpfung zum Programme-Ordner (als „Applications“ – verstehen alle)
STAGE=$(mktemp -d)
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "Büsi" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG" >/dev/null
rm -rf "$STAGE"

# ZIP als Alternative (ditto behält Signatur und Attribute)
ditto -c -k --keepParent "$APP" "$ZIP"

# Prüfsummen für die Seite
( cd dist && shasum -a 256 "Buesi-$VERSION.dmg" "Buesi-$VERSION.zip" > "SHA256SUMS-$VERSION.txt" )
# Download-Dateien auch neben die Landing Page legen
mkdir -p site/download
cp "$DMG" "$ZIP" "dist/SHA256SUMS-$VERSION.txt" site/download/
cp "$DMG" site/download/Buesi.dmg

echo "✅ $DMG, $ZIP"
cat "dist/SHA256SUMS-$VERSION.txt"
