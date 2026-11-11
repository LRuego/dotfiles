#!/usr/bin/env bash
# Thumbnails for the clipboard picker's images tab.
# Usage: clip_thumbs.sh <dir> <id>...
# Makes <dir>/<id>.png (fits 480x480) for each cliphist image id that has none, printing each id once its
# thumbnail exists, newest first as given. Thumbnails of ids not passed (gone from history) are deleted.

dir="$1"
shift
mkdir -p "$dir"

declare -A keep
for id in "$@"; do
    keep["$id.png"]=1
    out="$dir/$id.png"
    if [[ ! -s "$out" ]]; then
        cliphist decode "$id" | magick - -thumbnail '480x480>' "png:$out.tmp" 2>/dev/null && mv "$out.tmp" "$out"
        rm -f "$out.tmp"
    fi
    [[ -s "$out" ]] && echo "$id"
done

for f in "$dir"/*.png; do
    [[ -e "$f" && -z "${keep[${f##*/}]}" ]] && rm -f "$f"
done
exit 0
