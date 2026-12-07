#!/usr/bin/env bash
#
# Erzeugt appcast.xml (Sparkle-Update-Feed) aus dem Release-Zip.
#
# Der Feed enthält nur den NEUESTEN Eintrag (`--maximum-versions 1`; für
# eine abweichende Mindest-macOS-Version hielte generate_appcast je einen
# eigenen). Sparkle braucht für das Update nicht mehr.
#
# Release-Notes: Sparkle zeigt im Update-Dialog nur die Notes des
# angebotenen Eintrags. Damit trotzdem jeder sieht, was seit seiner Version
# neu ist, bettet der Eintrag die Notes aller Versionen seit Einführung von
# Sparkle ein (scripts/appcast-notes.sh); die App blendet die schon
# installierten aus (`ReleaseNotesFilter`).
#
# Die Enclosure-URL zeigt auf das Asset des GitHub-Releases zum passenden Tag;
# einen eigenen Updateserver gibt es nicht.
#
# Aufruf: scripts/make-appcast.sh <version>
#
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${1:-}"
BUILD_DIR=".build-release"
ZIP="$BUILD_DIR/iJIRA-$VERSION.zip"
REPO="entrecode/iJIRA"

if [ -z "$VERSION" ]; then
    echo "Aufruf: scripts/make-appcast.sh <version>" >&2
    exit 1
fi
if [ ! -f "$ZIP" ]; then
    echo "❌ $ZIP fehlt — erst scripts/notarize.sh laufen lassen." >&2
    exit 1
fi

GENERATE_APPCAST="$(find "$BUILD_DIR/SourcePackages/artifacts" .build/SourcePackages/artifacts \
    -name generate_appcast -type f 2>/dev/null | head -1)"
if [ -z "$GENERATE_APPCAST" ]; then
    echo "❌ generate_appcast nicht gefunden (Sparkle-Package nicht aufgelöst?)." >&2
    exit 1
fi

# Frisches Staging-Verzeichnis, damit generate_appcast nur dieses Archiv
# sieht.
STAGING="$BUILD_DIR/appcast-staging"
rm -rf "$STAGING"
mkdir -p "$STAGING"
cp "$ZIP" "$STAGING/"

# Gleichnamige .md-Datei neben dem Archiv wird von generate_appcast als
# Release-Notes übernommen.
scripts/appcast-notes.sh "$VERSION" > "$STAGING/iJIRA-$VERSION.md"

echo "==> appcast.xml erzeugen (Version $VERSION)"
echo "    (Die Keychain fragt ggf. nach dem Sparkle-Signaturschlüssel.)"
"$GENERATE_APPCAST" \
    --download-url-prefix "https://github.com/$REPO/releases/download/$VERSION/" \
    --link "https://github.com/$REPO" \
    --embed-release-notes \
    --maximum-versions 1 \
    -o appcast.xml \
    "$STAGING"

if ! grep -q "sparkle:edSignature" appcast.xml; then
    echo "❌ appcast.xml enthält keine Signatur — Schlüssel in der Keychain?" >&2
    exit 1
fi

echo "✅ appcast.xml geschrieben"
echo "   Muss mit nach main gepusht werden — die App liest ihn von"
echo "   https://raw.githubusercontent.com/$REPO/main/appcast.xml"
