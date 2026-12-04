#!/bin/zsh
# Gleicht den String Catalog mit dem Code ab — nach einem Build aufrufen.
#
#   scripts/sync-strings.sh [derived-data-pfad]   (Default: .build)
#
# 1. Trägt neue Texte aus dem letzten Build ein (xcstringstool sync) und
#    entfernt Texte, die es im Code nicht mehr gibt.
# 2. Schreibt für jeden Text einen expliziten deutschen Eintrag. Nötig, weil
#    Englisch die Fallback-Region ist (CFBundleDevelopmentRegion): Ohne
#    deutsche Tabelle zeigt macOS deutschen Nutzern sonst den englischen Text.
# 3. Listet je Sprache die Texte ohne Übersetzung auf.
set -euo pipefail
cd "$(dirname "$0")/.."

DERIVED="${1:-.build}"
CATALOG="iJIRA/Resources/Localizable.xcstrings"
OBJECTS="$DERIVED/Build/Intermediates.noindex/iJIRA.build/Debug/iJIRA.build/Objects-normal"

if [[ ! -d "$OBJECTS" ]]; then
    echo "Kein Build unter $DERIVED gefunden. Erst bauen, z. B.:" >&2
    echo "  xcodebuild -project iJIRA.xcodeproj -scheme iJIRA -configuration Debug -derivedDataPath $DERIVED build" >&2
    exit 1
fi

find "$OBJECTS" -name '*.stringsdata' -print0 \
    | xargs -0 xcrun xcstringstool sync "$CATALOG" --stringsdata

python3 -I - "$CATALOG" <<'PYEOF'
import json, sys

path = sys.argv[1]
catalog = json.load(open(path))
strings = catalog["strings"]
languages = ["de", "en", "es", "fr", "ja", "pt-BR"]

stale = [key for key, entry in strings.items() if entry.get("extractionState") == "stale"]
for key in stale:
    del strings[key]

for key, entry in strings.items():
    locs = entry.setdefault("localizations", {})
    de = locs.get("de")
    if de is None:
        locs["de"] = {"stringUnit": {"state": "translated", "value": key}}
    elif "stringUnit" in de:
        de["stringUnit"]["state"] = "translated"

with open(path, "w") as f:
    json.dump(catalog, f, ensure_ascii=False, indent=2, sort_keys=True, separators=(",", " : "))
    f.write("\n")

print(f"{len(strings)} Texte, {len(stale)} veraltete entfernt.")
complete = True
for lang in languages[1:]:
    missing = [key for key, entry in strings.items() if lang not in entry.get("localizations", {})]
    if missing:
        complete = False
        print(f"\n{lang}: {len(missing)} ohne Übersetzung")
        for key in missing:
            print(f"  {key!r}")
if complete:
    print("Alle Sprachen vollständig.")
PYEOF
