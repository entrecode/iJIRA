#!/usr/bin/env python3
"""Baut die Projektseite (site/) für GitHub Pages.

Trägt das neueste veröffentlichte Release ein — Version, Datum aus der
CHANGELOG.md, Größe und Link des Disk-Images — und blendet Release-Einträge
aus, die noch nicht veröffentlicht sind. So zeigt die Seite immer genau die
Version, die auch Sparkle anbietet, egal wann sie gebaut wird.

Aufruf: scripts/build-site.py <release.json> <ausgabe-ordner>
release.json kommt von `gh release view --json tagName,assets`.
"""
import json
import re
import shutil
import sys
from datetime import date
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
REPO = "entrecode/iJIRA"


def version_key(version):
    return tuple(int(part) for part in version.split("."))


def changelog_dates():
    text = (ROOT / "CHANGELOG.md").read_text(encoding="utf-8")
    return {m[1]: m[2] for m in re.finditer(r"^## \[(\d+\.\d+\.\d+)\] – (\d{4}-\d{2}-\d{2})", text, re.M)}


def display_date(iso):
    day = date.fromisoformat(iso)
    return f"{day.strftime('%b')} {day.day}, {day.year}"


def replace(pattern, repl, text, what):
    result, count = re.subn(pattern, repl, text)
    if count == 0:
        sys.exit(f"build-site: Platzhalter für {what} nicht gefunden — Markup in site/index.html geändert?")
    return result


def main(release_json, out_dir):
    release = json.loads(Path(release_json).read_text(encoding="utf-8"))
    version = release["tagName"]
    dmg = next(a for a in release["assets"] if a["name"].endswith(".dmg"))
    dmg_url = f"https://github.com/{REPO}/releases/download/{version}/{dmg['name']}"
    size = f"{dmg['size'] / 1_000_000:.1f} MB"
    dates = changelog_dates()
    if version not in dates:
        sys.exit(f"build-site: {version} fehlt in der CHANGELOG.md")

    html = (ROOT / "site" / "index.html").read_text(encoding="utf-8")

    html = replace(r'(data-release="version">)[^<]*', rf"\g<1>{version}", html, "Version")
    html = replace(r'(data-release="size">)[^<]*', rf"\g<1>{size}", html, "Größe")
    html = replace(r'href="[^"]*"( data-release="dmg")', rf'href="{dmg_url}"\1', html, "Download-Link")
    html = replace(r'(data-release="date" datetime=")[^"]*(">)[^<]*',
                   rf"\g<1>{dates[version]}\g<2>{display_date(dates[version])}", html, "Datum")

    # Release-Einträge (neueste zuerst): unveröffentlichte raus, Datum aus
    # der CHANGELOG, höchstens die drei neuesten.
    kept = []

    def entry(match):
        entry_version = match[1]
        if version_key(entry_version) > version_key(version) or len(kept) >= 3:
            return ""
        iso = dates.get(entry_version)
        if not iso:
            sys.exit(f"build-site: {entry_version} fehlt in der CHANGELOG.md")
        kept.append(entry_version)
        return re.sub(r'<time datetime="[^"]*">[^<]*</time>',
                      f'<time datetime="{iso}">{display_date(iso)}</time>', match[0])

    html = re.sub(r'\s*<article class="glass" data-version="([\d.]+)">.*?</article>', entry, html, flags=re.S)
    if version not in kept:
        print(f"::warning::site/index.html hat keinen Release-Eintrag für {version}")

    out = Path(out_dir)
    if out.exists():
        shutil.rmtree(out)
    shutil.copytree(ROOT / "site", out)
    (out / "index.html").write_text(html, encoding="utf-8")
    print(f"build-site: {version}, {size}, Releases {', '.join(kept)} → {out}")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2])
