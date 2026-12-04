#!/bin/zsh
# Screenshots der echten App mit erfundenen Daten (Demo-Modus) für die
# Projektseite. Baut die Demo-Variante (eigene Bundle-ID, eigenes URL-Schema,
# kein Netz, kein Schlüsselbund — siehe iJIRA/Demo/DemoMode.swift), legt den
# Neon-Hintergrund des App-Icons hinter die Fenster und nimmt jede Szene auf.
#
#   scripts/screenshots.sh [ausgabe-ordner [szene …]]
#
# Standard: alle Szenen nach site/shots.
#
# Braucht Bildschirmaufnahme- und Bedienungshilfen-Rechte für das Terminal,
# dazu xcodegen, cwebp und ImageMagick (brew install webp imagemagick).
# Die installierte iJIRA darf weiterlaufen.
set -euo pipefail
ROOT=${0:A:h:h}
OUT=${1:-$ROOT/site/shots}
BUILD=$ROOT/.build-demo
APP=$BUILD/Build/Products/Debug/iJIRA.app
TOOL=$BUILD/screenshot-tool
TMP=$(mktemp -d)
SCENES=(feed conversation issue board review timelog)
(( $# > 1 )) && SCENES=(${@:2})

cd "$ROOT"
echo "==> Demo-App bauen"
xcodegen generate -q
xcodebuild -project iJIRA.xcodeproj -scheme iJIRA -configuration Debug -derivedDataPath "$BUILD" \
  PRODUCT_BUNDLE_IDENTIFIER=de.entrecode.iJIRA.demo IJIRA_URL_SCHEME=ijira-demo -quiet build
swiftc -O scripts/screenshot-tool.swift -o "$TOOL"

demo_pids() { pgrep -f "$APP/Contents/MacOS/iJIRA" || true; }
cleanup() {
  for pid in $(demo_pids); do kill $pid 2>/dev/null || true; done
  [[ -n "${BACKDROP:-}" ]] && kill $BACKDROP 2>/dev/null || true
  rm -rf "$TMP"
}
trap cleanup EXIT
cleanup_running=$(demo_pids); [[ -n "$cleanup_running" ]] && kill $cleanup_running && sleep 1

"$TOOL" backdrop & BACKDROP=$!
sleep 1
mkdir -p "$OUT"

for scene in $SCENES; do
  echo "==> $scene"
  kill -USR1 $BACKDROP; sleep 0.5
  open -n "$APP" --args -AppleLanguages "(en)" -AppleLocale en_US -AppleAccentColor 4 -DemoAppearance dark -DemoScene $scene
  sleep 7
  pid=$(demo_pids | head -1)
  kinds=(main); [[ $scene == feed || $scene == conversation ]] && kinds=(popover)
  [[ $scene == timelog ]] && kinds=(main child)
  # Ausschnitt-Aufnahmen nehmen alles mit, was darüber liegt (Mitteilungen
  # anderer Apps) — dann warten.
  for kind in $kinds; do
    for attempt in 1 2 3 4 5 6; do
      if blockers=$("$TOOL" occluded $pid $kind); then
        echo "   überdeckt, warte: $blockers"; sleep 5
      else
        break
      fi
      [[ $attempt == 6 ]] && { echo "   immer noch überdeckt, Abbruch"; exit 1; }
    done
  done
  # Form (runde Ecken, Popover-Pfeil) aus der Fensteraufnahme, Inhalt samt
  # durchscheinendem Hintergrund aus dem Bildschirmausschnitt. Glas ist in
  # der Fensteraufnahme nur teilweise deckend — als Maske zählt nur die Form:
  # alles ab 4 % Deckkraft wird voll deckend.
  if [[ $scene == timelog ]]; then
    # Rechte obere Fensterecke mit Zeit-Button und dem Popover, das über den
    # Fensterrand hinausragt. Die Fensteraufnahme enthält das Popover schon
    # (es ist ein Kindfenster); sie beginnt an der linken oberen Ecke von
    # Fenster und Popover zusammen.
    IFS=, read -r mx my mw mh <<< "$("$TOOL" bounds $pid main)"
    IFS=, read -r px py pw ph <<< "$("$TOOL" bounds $pid child)"
    cx=$((px - 140)); cy=$my; cw=$((px + pw + 20 - cx)); ch=$((py + ph + 24 - cy))
    ux=$(( mx < px ? mx : px )); uy=$(( my < py ? my : py ))
    uw=$(( (mx + mw > px + pw ? mx + mw : px + pw) - ux ))
    screencapture -x -o -l $("$TOOL" window $pid main) "$TMP/$scene-shape.png"
    screencapture -x -R$cx,$cy,$cw,$ch "$TMP/$scene-region.png"
    scale=$(( $(magick identify -quiet -format %w "$TMP/$scene-region.png") / cw ))
    shape_w=$(magick identify -quiet -format %w "$TMP/$scene-shape.png")
    (( shape_w == uw * scale )) || { echo "   Fensteraufnahme ohne Popover ($shape_w px statt $((uw * scale)))"; exit 1; }
    magick -quiet "$TMP/$scene-shape.png" -alpha extract -level 0,4% \
      -crop $((cw * scale))x$((ch * scale))+$(((cx - ux) * scale))+$(((cy - uy) * scale)) +repage \
      -background black -extent $((cw * scale))x$((ch * scale)) "$TMP/$scene-mask.png"
  else
    screencapture -x -o -l $("$TOOL" window $pid $kinds[1]) "$TMP/$scene-shape.png"
    screencapture -x -R$("$TOOL" bounds $pid $kinds[1]) "$TMP/$scene-region.png"
    magick -quiet "$TMP/$scene-shape.png" -alpha extract -level 0,4% "$TMP/$scene-mask.png"
  fi
  magick -quiet "$TMP/$scene-region.png" "$TMP/$scene-mask.png" \
    -alpha off -compose CopyOpacity -composite "$TMP/$scene.png"
  cwebp -quiet -q 82 -alpha_q 100 "$TMP/$scene.png" -o "$OUT/$scene.webp"
  kill $pid
  sleep 1
done

ls -l "$OUT"
