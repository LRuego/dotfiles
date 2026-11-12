#!/usr/bin/env python3
"""Builds assets/glyphs.tsv and assets/symbols.tsv for the emoji picker's glyph and symbol sets.

Glyphs: every named Nerd Font icon (private use area) in the shell's font, JetBrainsMono Nerd Font.
Symbols: Unicode characters from a few blocks (arrows, math, punctuation, ...) that the same font draws.
Nothing is downloaded: names come from the font itself and Python's unicodedata.

Output, one per line: char \t name \t group
Rerun after a nerd-fonts or Python update: python3 -I scripts/build_glyphs.py
"""
import pathlib
import subprocess
import unicodedata

from fontTools.ttLib import TTFont

FAMILY = "JetBrainsMono Nerd Font"
ASSETS = pathlib.Path(__file__).resolve().parent.parent / "assets"

# Group -> code point ranges, in tab order. A character goes to the first group that lists it.
SYMBOLS = {
    "arrows":   [(0x2190, 0x21FF), (0x27F0, 0x27FF), (0x2900, 0x297F)],
    "math":     [(0x00B1, 0x00B1), (0x00D7, 0x00D7), (0x00F7, 0x00F7), (0x2200, 0x22FF), (0x2150, 0x218F)],
    "punct":    [(0x00A1, 0x00BF), (0x2010, 0x205F)],
    "greek":    [(0x0391, 0x03C9)],
    "super":    [(0x00B2, 0x00B3), (0x00B9, 0x00B9), (0x2070, 0x209F)],
    "currency": [(0x0024, 0x0024), (0x00A2, 0x00A5), (0x20A0, 0x20CF)],
    "box":      [(0x2500, 0x259F)],
    "shapes":   [(0x25A0, 0x25FF), (0x2600, 0x26FF), (0x2700, 0x27BF)],
}


# Unicode categories that draw nothing (format, control, spaces, combining marks): useless as picks.
INVISIBLE = {"Cf", "Cc", "Zs", "Zl", "Zp", "Mn", "Me"}


def font_path():
    # fc-match always answers, falling back to another font when the family is missing; refuse that.
    out = subprocess.run(["fc-match", "-f", "%{family}\n%{file}", FAMILY], capture_output=True, text=True, check=True)
    families, path = out.stdout.split("\n", 1)
    if FAMILY not in families.split(","):
        raise SystemExit(f"{FAMILY} is not installed (fc-match gave {families}); not overwriting the tables")
    return path


def main():
    cmap = TTFont(font_path()).getBestCmap()

    # Nerd Font names look like "md-clipboard_check"; the part before the dash is the icon set.
    glyphs = sorted((name, cp) for cp, name in cmap.items() if cp >= 0xE000 and "-" in name)
    with open(ASSETS / "glyphs.tsv", "w", encoding="utf-8") as f:
        for name, cp in glyphs:
            f.write(f"{chr(cp)}\t{name}\t{name.split('-')[0]}\n")

    seen = set()
    count = 0
    with open(ASSETS / "symbols.tsv", "w", encoding="utf-8") as f:
        for group, ranges in SYMBOLS.items():
            for lo, hi in ranges:
                for cp in range(lo, hi + 1):
                    name = unicodedata.name(chr(cp), "")
                    if cp in seen or cp not in cmap or not name or unicodedata.category(chr(cp)) in INVISIBLE:
                        continue
                    seen.add(cp)
                    count += 1
                    f.write(f"{chr(cp)}\t{name.lower()}\t{group}\n")

    print(f"{len(glyphs)} glyphs, {count} symbols")


if __name__ == "__main__":
    main()
