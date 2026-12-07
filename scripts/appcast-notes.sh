#!/usr/bin/env bash
#
# Gibt die Release-Notes für den Sparkle-Update-Dialog aus: die Abschnitte
# aller Versionen bis einschließlich <version> aus der CHANGELOG.md, neueste
# zuerst, jede unter der Überschrift „# iJIRA X.Y.Z".
#
# Warum alle: Sparkle zeigt im Dialog nur die Notes des angebotenen
# appcast-Eintrags. Wer von 1.4.0 auf 1.6.1 springt, sähe sonst nur 1.6.1.
# Die App blendet beim Anzeigen alles aus, was schon installiert ist
# (`ReleaseNotesFilter`) — die Überschrift „iJIRA X.Y.Z" ist ihr Anker und
# darf deshalb nicht umformuliert werden.
#
# Zurück reicht die Liste bis zur ersten Version nach 1.1.0: Ältere
# Installationen haben kein Sparkle und bekommen nie ein Update angeboten.
#
# Aufruf: scripts/appcast-notes.sh <version>
#
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${1:-}"
FIRST_SPARKLE_VERSION="1.1.0"

if [[ ! "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    echo "Aufruf: scripts/appcast-notes.sh <major.minor.patch>" >&2
    exit 1
fi
if ! grep -q "^## \[$VERSION\]" CHANGELOG.md; then
    echo "❌ CHANGELOG.md hat keinen Abschnitt für $VERSION." >&2
    exit 1
fi

awk -v ver="$VERSION" -v floor="$FIRST_SPARKLE_VERSION" '
    function key(v,    p) { split(v, p, "."); return p[1] * 1000000 + p[2] * 1000 + p[3] }
    # Versions-Abschnitt: "## [1.6.1] – 2026-12-07"
    /^## \[[0-9]+\.[0-9]+\.[0-9]+\]/ {
        match($0, /[0-9]+\.[0-9]+\.[0-9]+/)
        v = substr($0, RSTART, RLENGTH)
        show = key(v) <= key(ver) && key(v) > key(floor)
        if (show) { pending = ""; if (started) print ""; print "# iJIRA " v; started = 1 }
        next
    }
    # "## [Unreleased]" und die Link-Referenzen am Dateiende
    /^## \[/ || /^\[[^]]*\]: / { show = 0; next }
    # Leerzeilen erst ausgeben, wenn noch Text folgt — so stehen zwischen
    # den Abschnitten keine doppelten und am Ende keine Leerzeilen.
    show && /^[[:space:]]*$/ { pending = pending "\n"; next }
    show { printf "%s", pending; pending = ""; print }
' CHANGELOG.md
