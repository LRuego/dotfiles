#!/usr/bin/env python3
"""Builds the Phosphor UI icons in assets/icons/ from the manifest assets/icons/icons.tsv.

Each manifest row is: file \t phosphor name \t weight \t optional SVG transform (e.g. rotate(-90 128 128)).
Downloads the SVG from @phosphor-icons/core on jsDelivr, gives it the set's header (16x16, fill #ffffff, so Quickshell's
colorize can tint it), wraps it in <g transform> when the row has one, and writes it. Then checks that every icon path in
core/Assets.qml exists and lists icon files nothing points at.

Rerun after editing the manifest or bumping the version: python3 -I scripts/build_icons.py
"""
import pathlib
import re
import urllib.request

VERSION = "2.1.1"
ROOT = pathlib.Path(__file__).resolve().parent.parent
ICONS = ROOT / "assets" / "icons"
ASSETS_QML = ROOT / "core" / "Assets.qml"
URL = "https://cdn.jsdelivr.net/npm/@phosphor-icons/core@{v}/assets/{w}/{n}{s}.svg"
HEADER = '<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" fill="#ffffff" viewBox="0 0 256 256">'


def rows():
    for line in (ICONS / "icons.tsv").read_text().splitlines():
        if line.strip() and not line.startswith("#"):
            file, name, weight, *rest = line.split("\t")
            yield file, name, weight, rest[0] if rest else ""


def fetch(name, weight):
    url = URL.format(v=VERSION, w=weight, n=name, s="" if weight == "regular" else f"-{weight}")
    with urllib.request.urlopen(url, timeout=20) as r:
        svg = r.read().decode()
    inner = re.search(r"<svg[^>]*>(.*)</svg>", svg, re.S)
    if not inner or 'viewBox="0 0 256 256"' not in svg:
        raise ValueError(f"unexpected SVG from {url}")
    return inner.group(1).strip()


def main():
    built = set()
    for file, name, weight, transform in rows():
        inner = fetch(name, weight)
        if transform:
            inner = f'<g transform="{transform}">{inner}</g>'
        out = ICONS / file
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text(f"{HEADER}{inner}</svg>\n")
        built.add(file)
        print(f"{file:40} {name} ({weight}{', ' + transform if transform else ''})")

    used = set(re.findall(r'_resolve\("icons/([^"]+)"\)', ASSETS_QML.read_text()))
    missing = sorted(f for f in used if not (ICONS / f).exists())
    unused = sorted(str(p.relative_to(ICONS)) for p in ICONS.rglob("*.svg") if str(p.relative_to(ICONS)) not in used)
    print(f"\n{len(built)} icons built")
    if missing:
        print("missing (in Assets.qml, no file):", *missing, sep="\n  ")
    if unused:
        print("not used by Assets.qml:", *unused, sep="\n  ")
    if missing:
        raise SystemExit(1)


if __name__ == "__main__":
    main()
