#!/bin/bash
# scripts/ocr.sh: reading for the text extractor (scripts/capture.sh text, SUPER+SHIFT+A) and the clipboard picker's
# `t` key (services/ui/ClipboardService.qml). Usage and output: scripts/README.md.
#   ocr.sh read FILE [--one-line]
# Reading copies what's in the image: a QR code or barcode copies what it encodes, otherwise tesseract reads the text.
# Tesseract reads dark-on-light text at a decent size best, so the image is grayed, inverted when its background is
# dark, and scaled 3x (fixes misreads like "hyprland.lua" -> "nypriand.iua" in small UI fonts). OCR_LANGS overrides
# the languages (e.g. "eng+jpn"; needs the tesseract-data-* package).

notify() { notify-send -a "Text extraction" "$@"; }
copied() {  # copied SUMMARY TEXT
    printf '%s' "$2" | wl-copy
    notify "$1" "$(printf '%s' "$2" | head -c 200)"
}

TMP=$(mktemp -d) || exit 1
trap 'rm -rf "$TMP"' EXIT

# --- READ ---
read_image() {  # read_image FILE [--one-line]
    local shot=$1 one=$2 code text negate=()
    [[ -s $shot ]] || { notify "Text extraction" "Couldn't read the image."; exit 1; }

    # Gray, inverted when dark, 3x: what tesseract reads, and a second try for codes drawn light on dark.
    [[ $(magick "$shot" -colorspace Gray -format '%[fx:mean<0.5]' info:) == 1 ]] && negate=(-negate)
    magick "$shot" -colorspace Gray "${negate[@]}" -resize 300% -normalize "$TMP/pre.png" || exit 1

    # Codes of any kind (QR, barcodes) in the image; one line per code when there are several.
    code=$(zbarimg -q --raw "$shot" 2>/dev/null || zbarimg -q --raw "$TMP/pre.png" 2>/dev/null)
    if [[ -n $code ]]; then
        copied "Copied QR code" "$code"
        exit 0
    fi

    text=$(tesseract "$TMP/pre.png" stdout --oem 1 --psm 6 -l "${OCR_LANGS:-eng}" --dpi 300 \
        -c preserve_interword_spaces=1 2>/dev/null)
    text=$(printf '%s' "$text" | sed -e 's/[[:space:]]*$//')  # tesseract ends with a form feed and blank lines
    # Widely spaced lines (a terminal's) come back with a blank line after each: when blank lines are systematic,
    # they're dropped; a few real paragraph breaks are kept.
    text=$(printf '%s\n' "$text" | awk '{ line[NR] = $0; if ($0 ~ /^[[:space:]]*$/) blank++; else filled++ }
        END { drop = filled > 1 && blank >= filled - 1
              for (i = 1; i <= NR; i++) if (!(drop && line[i] ~ /^[[:space:]]*$/)) print line[i] }')
    if [[ -z $text ]]; then
        notify "Text extraction" "No text found in the selection."
        exit 1
    fi

    if [[ $one == --one-line ]]; then
        # Words split by a line-end hyphen are joined, every other line break becomes a space, runs of spaces one.
        text=$(printf '%s' "$text" | sed -e ':a;N;$!ba' -e 's/\([[:alpha:]]\)-\n\([[:lower:]]\)/\1\2/g' \
            -e 's/[[:space:]]*\n[[:space:]]*/ /g' -e 's/[[:space:]]\{2,\}/ /g')
        copied "Copied as one line" "$text"
    else
        copied "Copied text" "$text"
    fi
}

case $1 in
    read) read_image "$2" "$3" ;;
    *) echo "usage: ocr.sh read FILE [--one-line]" >&2
       exit 2 ;;
esac
