#!/usr/bin/env bash
# scripts/taildrop_notify.sh
# Receives Taildrop files into ~/Downloads/Taildrop and notifies for each one. The notification carries the file's
# path (x-taildrop-path), which Quickshell turns into copy/open icons, and a preview (image-path): the image itself,
# or a thumbnail for PDFs, videos and HEIC photos.
# Exits with tailscale's status, so when the receiver dies the service fails and systemd restarts it.
#
#   taildrop_notify.sh                 receive and notify (the service)
#   taildrop_notify.sh --notify FILE   notify for a file already on disk, through the same code (testing, re-sending)
set -o pipefail

TAILDROP_DIR="$HOME/Downloads/Taildrop"
THUMB_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/quickshell/taildrop-thumbs"

# Prints a preview image for the file, or nothing: images Qt draws are used as they are; the rest get a 512 px PNG.
preview_for() {
    local path="$1" mime thumb
    mime=$(file -b --mime-type -- "$path")
    case "$mime" in
        image/jpeg|image/png|image/gif|image/webp|image/svg+xml|image/bmp)
            printf '%s' "$path"; return ;;
        application/pdf|video/*|image/heic|image/heif|image/avif) ;;
        *) return ;;
    esac
    mkdir -p "$THUMB_DIR"
    thumb="$THUMB_DIR/$(printf '%s' "$path" | md5sum | cut -d' ' -f1).png"
    case "$mime" in
        application/pdf) timeout 10 pdftoppm -png -singlefile -scale-to 512 -f 1 -l 1 -- "$path" "${thumb%.png}" ;;
        video/*)         timeout 10 ffmpegthumbnailer -i "$path" -o "$thumb" -s 512 -q 8 ;;
        image/*)         timeout 10 magick "$path[0]" -auto-orient -thumbnail '512x512>' "$thumb" ;;
    esac >/dev/null 2>&1
    [ -s "$thumb" ] && printf '%s' "$thumb"
}

notify_received() {
    local path="$1" name="${1##*/}" preview
    local hints=(--hint=string:x-taildrop-path:"$path")
    preview=$(preview_for "$path")
    [ -n "$preview" ] && hints+=(--hint=string:image-path:"$preview")
    notify-send "TailDrop" "Received '$name'" -a "Tailscale" -u normal "${hints[@]}"
}

if [ "${1:-}" = "--notify" ]; then
    [ -f "${2:-}" ] || { echo "usage: $0 --notify FILE" >&2; exit 2; }
    notify_received "$(realpath -- "$2")"
    exit
fi

mkdir -p "$TAILDROP_DIR"

tailscale file get --loop --verbose "$TAILDROP_DIR" 2>&1 | while IFS= read -r line; do
    # "wrote <name> as <path> (<size> bytes)": the path is absolute, so anchoring on " as /" keeps names containing
    # " as " intact; the size is dropped.
    [[ "$line" =~ wrote\ (.+)\ as\ (/.+)$ ]] || continue
    filepath="${BASH_REMATCH[2]}"
    [[ "$filepath" =~ ^(.+)\ \([0-9]+\ bytes\)$ ]] && filepath="${BASH_REMATCH[1]}"
    notify_received "$filepath"
done
exit "${PIPESTATUS[0]}"
