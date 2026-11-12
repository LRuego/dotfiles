#!/usr/bin/env python3
"""Builds assets/emoji.tsv for the emoji picker.

Sources: Unicode's emoji-test.txt (order, groups, names) and CLDR's English annotations (keywords).
Only emoji Noto Color Emoji can draw are kept (single code points from its cmap, sequences from its GSUB ligatures).
Skin-tone variants are folded under their base emoji; mixed-tone sequences are dropped.

Output, one emoji per line: emoji \t name \t keywords (space-separated) \t group \t tones (5 variants, comma-separated)
Rerun after a Unicode or noto-fonts-emoji update: scripts/build_emoji.py
"""
import json
import pathlib
import sys
import urllib.request

from fontTools.ttLib import TTFont

EMOJI_TEST = "https://unicode.org/Public/emoji/latest/emoji-test.txt"
CLDR = "https://raw.githubusercontent.com/unicode-org/cldr-json/main/cldr-json"
ANNOTATIONS = [
    f"{CLDR}/cldr-annotations-full/annotations/en/annotations.json",
    f"{CLDR}/cldr-annotations-derived-full/annotationsDerived/en/annotations.json",
]
FONT = "/usr/share/fonts/noto/NotoColorEmoji.ttf"
OUT = pathlib.Path(__file__).resolve().parent.parent / "assets" / "emoji.tsv"

TONES = [chr(c) for c in range(0x1F3FB, 0x1F400)]
GROUPS = {
    "Smileys & Emotion": "smileys",
    "People & Body": "people",
    "Animals & Nature": "animals",
    "Food & Drink": "food",
    "Travel & Places": "travel",
    "Activities": "activities",
    "Objects": "objects",
    "Symbols": "symbols",
    "Flags": "flags",
}


def fetch(url):
    with urllib.request.urlopen(url, timeout=30) as r:
        return r.read().decode("utf-8")


def plain(seq):
    # FE0F (emoji presentation) is optional in the font's ligatures and in CLDR keys.
    return seq.replace("\ufe0f", "")


def drawable():
    font = TTFont(FONT)
    cmap = font.getBestCmap()
    glyph_cp = {g: chr(c) for c, g in cmap.items()}
    seqs = set(glyph_cp.values())
    for lookup in font["GSUB"].table.LookupList.Lookup:
        for sub in lookup.SubTable:
            if lookup.LookupType == 7:
                sub = sub.ExtSubTable
            for first, ligs in getattr(sub, "ligatures", {}).items():
                for lig in ligs:
                    parts = [first] + list(lig.Component)
                    if all(p in glyph_cp for p in parts):
                        seqs.add("".join(glyph_cp[p] for p in parts))
    return {plain(s) for s in seqs}


def keywords():
    words = {}
    for url in ANNOTATIONS:
        data = json.loads(fetch(url))
        root = data.get("annotations") or data.get("annotationsDerived")
        for emoji, info in root["annotations"].items():
            words.setdefault(plain(emoji), []).extend(info.get("default", []))
    return words


def main():
    can_draw = drawable()
    words = keywords()
    entries, order, tones = {}, [], {}
    # Bases by their FE0F-less form: a tone variant drops FE0F ("🖐🏽"), while the base entry keeps it ("🖐️").
    by_plain = {}
    group = None
    for line in fetch(EMOJI_TEST).splitlines():
        if line.startswith("# group:"):
            group = GROUPS.get(line.split(":", 1)[1].strip())
            continue
        if not group or "; fully-qualified" not in line:
            continue
        emoji, name = line.split("#", 1)[1].strip().split(" ", 1)
        name = name.split(" ", 1)[1]  # drops the "E15.0" version
        if plain(emoji) not in can_draw:
            continue
        used = {t for t in TONES if t in emoji}
        if used:
            base = by_plain.get(plain("".join(c for c in emoji if c not in TONES)))
            if len(used) == 1 and base:
                tones.setdefault(base, [None] * 5)[TONES.index(used.pop())] = emoji
            continue
        entries[emoji] = (name, group)
        by_plain[plain(emoji)] = emoji
        order.append(emoji)

    lines = []
    for emoji in order:
        name, group = entries[emoji]
        kw = []
        for w in words.get(plain(emoji), []):
            for part in w.lower().split():
                if part not in kw and part not in name.lower().split():
                    kw.append(part)
        variants = tones.get(emoji, [])
        tone_col = ",".join(variants) if len(variants) == 5 and all(variants) else ""
        lines.append("\t".join([emoji, name, " ".join(kw), group, tone_col]))

    OUT.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"{len(lines)} emoji, {sum(1 for e in order if e in tones)} with tones -> {OUT}", file=sys.stderr)


if __name__ == "__main__":
    main()
