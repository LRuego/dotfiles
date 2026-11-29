#!/bin/bash
# scripts/capture.sh: the capture overlay's grabs and what a pick turns into (services/ui/capture/CaptureService.qml).
# Usage and output: scripts/README.md.
#   capture.sh scan DIR [--codes] NAME...                grab each monitor to DIR/NAME.ppm, list windows (and QR codes)
#   capture.sh codes DIR NAME...                         the QR codes on grabs already taken
#   capture.sh text DIR X Y W H SCREENS [--one-line]     read a region of the desktop (scripts/ocr.sh)
#   capture.sh shot DIR X Y W H SCREENS                  a region as a screenshot: saved and copied (quick copy)
#   capture.sh crop DIR X Y W H SCREENS OUT              a region into the file OUT (the image editor's)
#   capture.sh pixel DIR NAME X Y SW SH                  one pixel of a grab
# DIR is one capture's own folder (CaptureService makes a new one each time): text, shot, crop and pixel remove it
# when they're done with the grabs (each ~22 MB on a 5120x1440 monitor, in RAM), and scan removes ones left behind.
# Only ever a numbered folder inside a folder named capture (drop()).
# Regions are in global logical coordinates and may span monitors: they're cut from every grab they touch
# (DIR/NAME.ppm) and stitched. SCREENS is "NAME:X,Y,W,H;..." per monitor (logical); a scaled monitor's grab is larger
# than its logical size, so each part is scaled to the grab's pixels.

HERE=$(dirname "$(readlink -f "$0")")
SHOTS=$HOME/Pictures/Screenshots

TMP=$(mktemp -d) || exit 1
trap 'rm -rf "$TMP"' EXIT

# --- SCAN ---
# Prints JSON lines. {"frame": NAME, "w", "h"} per grab as soon as all are taken (the overlay waits for them before
# drawing over its frozen frame, so a grab never sees its own UI). Then {"window": {...}} per window on a shown
# workspace, front-most first, in global logical coordinates. With --codes, then the codes (see codes()).
scan() {
    local dir=$1 codes=0 name w h jobs=()
    shift
    [[ $1 == --codes ]] && { codes=1; shift; }
    # Folders of earlier captures nothing finished with (a crash, a reload mid-pick); a pick still running is newer.
    # Only a capture folder's own (numbered) siblings: DIR must be <...>/capture/<number>, never anything above it.
    local base=${dir%/*}
    if [[ ${base##*/} == capture && ${dir##*/} =~ ^[0-9]+$ ]]; then
        find "$base" -mindepth 1 -maxdepth 1 -type d -regex '.*/[0-9]+' -mmin +5 -exec rm -rf -- {} + 2>/dev/null
    else
        echo "capture.sh: DIR must be a numbered folder in a capture folder: $dir" >&2
        exit 2
    fi
    mkdir -p "$dir" || exit 1
    for name in "$@"; do
        grim -o "$name" -t ppm "$dir/$name.ppm" &
        jobs+=($!)
    done
    wait "${jobs[@]}"

    for name in "$@"; do
        [[ -s $dir/$name.ppm ]] || continue
        read -r w h < <(head -n 2 "$dir/$name.ppm" | tail -n 1)  # P6 header: magic, then "W H"
        printf '{"frame": "%s", "w": %d, "h": %d}\n' "$name" "$w" "$h"
    done

    windows
    (( codes )) && codes "$dir" "$@"
    return 0
}

# --- CODES ---
# {"code": {"screen", "x", "y", "w", "h", "data"}} per QR code on the grabs, in the grab's pixels. QR codes only, zbar
# on every other pixel row, capped at 0.6 s per monitor: barcodes over a whole screen of text could be read out of
# nothing. Only text mode asks for them (scan --codes, or this when switching to it).
codes() {
    local dir=$1 name jobs=()
    shift
    for name in "$@"; do
        [[ -s $dir/$name.ppm ]] || continue
        timeout 0.6 zbarimg -q --xml -Sdisable -Sqrcode.enable -Sx-density=2 -Sy-density=2 "$dir/$name.ppm" \
            > "$dir/$name.xml" 2>/dev/null &
        jobs+=($!)
    done
    (( ${#jobs[@]} )) && wait "${jobs[@]}"
    python3 -I - "$dir" "$@" <<'EOF'
import json, pathlib, sys, xml.etree.ElementTree as ET
NS = "{http://zbar.sourceforge.net/2008/barcode}"
d = pathlib.Path(sys.argv[1])
for name in sys.argv[2:]:
    try:
        root = ET.parse(d / f"{name}.xml").getroot()
    except (OSError, ET.ParseError):
        continue
    for sym in root.iter(NS + "symbol"):
        poly, data = sym.find(NS + "polygon"), sym.find(NS + "data")
        if poly is None or data is None or not data.text:
            continue
        pts = [tuple(int(v) for v in p.split(",")) for p in poly.get("points").split()]
        xs, ys = [p[0] for p in pts], [p[1] for p in pts]
        print(json.dumps({"code": {"screen": name, "x": min(xs), "y": min(ys), "w": max(xs) - min(xs),
                                   "h": max(ys) - min(ys), "data": data.text}}))
EOF
}

# Windows on every monitor's shown workspace (and open special workspace). Front-most first: special workspaces,
# fullscreen, floating, then the most recently focused.
windows() {
    local shown
    shown=$(hyprctl monitors -j 2>/dev/null |
        jq -c '[.[] | .activeWorkspace.id, (.specialWorkspace.id | select(. != 0))]') || return 0
    hyprctl clients -j 2>/dev/null | jq -c --argjson shown "$shown" '
        def full: .fullscreen | if type == "boolean" then . else . > 0 end;
        map(select(.mapped and (.hidden | not) and .size[0] > 0 and .size[1] > 0
                   and (.workspace.id as $w | $shown | index($w))))
        | sort_by([(if .workspace.id < 0 then 0 else 1 end), (if full then 0 else 1 end),
                   (if .floating then 0 else 1 end), .focusHistoryID])
        | .[] | {window: {address, class, title, x: .at[0], y: .at[1], w: .size[0], h: .size[1]}}'
}

# Removes a capture's grab folder: only <...>/capture/<number>, anything else is refused (a caller passing the wrong
# argument must never get a parent folder deleted).
drop() {
    local dir=$1
    [[ ${dir%/*} == */capture && ${dir##*/} =~ ^[0-9]+$ ]] || { echo "capture.sh: not removing $dir" >&2; return 1; }
    rm -rf -- "$dir"
}

# The grabs are gone (a new capture started, or the runtime dir was cleared): say so under the mode's name.
missing() {
    notify-send -a "$1" "$1 failed" "The screen grab is missing; take it again."
    exit 1
}

# --- COMPOSE ---
# The region from every grab it touches, into OUT. One monitor: a plain crop at the grab's resolution. Several: a
# canvas at the largest scale among them, each part scaled to it and placed where it sits (gaps stay transparent).
compose() {  # compose DIR X Y W H SCREENS OUT
    python3 -I - "$@" <<'PY'
import subprocess, sys
d, X, Y, W, H, screens, out = sys.argv[1], *map(float, sys.argv[2:6]), sys.argv[6], sys.argv[7]
parts = []
for spec in filter(None, screens.split(";")):
    name, geo = spec.split(":", 1)
    sx, sy, sw, sh = map(float, geo.split(","))
    x0, y0, x1, y1 = max(X, sx), max(Y, sy), min(X + W, sx + sw), min(Y + H, sy + sh)
    if x1 - x0 < 1 or y1 - y0 < 1:
        continue
    f = f"{d}/{name}.ppm"
    try:
        with open(f, "rb") as fh:
            fh.readline()
            iw, ih = map(int, fh.readline().split())
    except (OSError, ValueError):
        continue
    kx, ky = iw / sw, ih / sh
    crop = f"{round((x1 - x0) * kx)}x{round((y1 - y0) * ky)}+{round((x0 - sx) * kx)}+{round((y0 - sy) * ky)}"
    parts.append((f, crop, kx, x0, y0, x1, y1))
if not parts:
    sys.exit(1)
if len(parts) == 1:
    f, crop, *_ = parts[0]
    sys.exit(subprocess.run(["magick", f, "-crop", crop, "+repage", out]).returncode)
K = max(p[2] for p in parts)
cmd = ["magick", "-size", f"{round(W * K)}x{round(H * K)}", "xc:none"]
for f, crop, k, x0, y0, x1, y1 in parts:
    size = f"{round((x1 - x0) * K)}x{round((y1 - y0) * K)}!"
    cmd += ["(", f, "-crop", crop, "+repage", "-resize", size, ")",
            "-geometry", f"+{round((x0 - X) * K)}+{round((y0 - Y) * K)}", "-composite"]
sys.exit(subprocess.run(cmd + [out]).returncode)
PY
}

# --- SHOT ---
# Quick copy: saved to ~/Pictures/Screenshots and copied. Without quick copy a pick is edited instead (capture.sh crop
# and the image editor, CaptureService).
shot() {  # shot DIR X Y W H SCREENS
    local out
    mkdir -p "$SHOTS"
    out=$SHOTS/$(date '+%Y%m%d-%H%M%S').png
    compose "${@:1:6}" "$out" || missing "Screenshot"
    drop "$1"
    wl-copy --type image/png < "$out"
    # A preview (image-path) and the card's copy/open icons (x-quickshell-file, NotificationService)
    notify-send -a "Screenshot" -h "string:image-path:$out" -h "string:x-quickshell-file:$out" \
        "Screenshot copied" "${out##*/}"
}

# --- PIXEL ---
# "R G B" (0–255) of one pixel of a grab: the color mode's fallback when the overlay can't read the grab itself.
pixel() {  # pixel DIR NAME X Y SW SH
    local file=$1/$2.ppm iw ih px py
    read -r iw ih < <(magick identify -format '%w %h' "$file" 2>/dev/null)
    [[ -n $iw && -n $ih ]] || exit 1
    px=$(awk -v v="$3" -v k="$iw" -v s="$5" 'BEGIN { printf "%d", v * k / s }')
    py=$(awk -v v="$4" -v k="$ih" -v s="$6" 'BEGIN { printf "%d", v * k / s }')
    magick "$file" -crop "1x1+$px+$py" -depth 8 \
        -format '%[fx:int(255*r+0.5)] %[fx:int(255*g+0.5)] %[fx:int(255*b+0.5)]' info:
}

case $1 in
    scan)  shift; scan "$@" ;;
    codes) shift; codes "$@" ;;
    pixel) shift; pixel "$@"; drop "$1" ;;
    text)
        compose "${@:2:6}" "$TMP/text.png" || missing "Text extraction"
        drop "$2"
        "$HERE/ocr.sh" read "$TMP/text.png" "$8" ;;
    crop)
        [[ -n $8 ]] || exit 2
        compose "${@:2:6}" "$8" || missing "Screenshot"
        drop "$2" ;;
    shot)  shift; shot "$@" ;;
    *) echo "usage: capture.sh scan DIR [--codes] NAME... | codes DIR NAME... | text|shot DIR X Y W H SCREENS" \
            "[--one-line] | crop DIR X Y W H SCREENS OUT | pixel DIR NAME X Y SW SH" >&2
       exit 2 ;;
esac
